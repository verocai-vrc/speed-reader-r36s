-- Sessão de leitura: posição, relógio e navegação sobre um Book. Porta ReadingLoop::update do Nano,
-- com recuperação de até 4 palavras por quadro e realinhamento do relógio depois disso.
-- O que não é do Nano fica por fora da fórmula: início suave e repetição lenta passam outro ppm a
-- pacing.wordDurationMs; cartão de capítulo e virada de página somam pausa à duração.
local pacing = require("pacing")

local M = {}
local S = {}
S.__index = S

M.MAX_CATCH_UP = 4
M.SAVE_INTERVAL_MS = 10000
M.CARD_MS = 1500
M.SOFT_START_MS, M.SOFT_START_FROM = 5000, 0.8
M.SLOW_FACTOR = 0.75
M.RESUME_CONTEXT_MS = 120000

function M.new(book, cfg, startIndex)
    local n = book:count()
    local self = setmetatable({ book = book, cfg = cfg, n = n, i = 1, last = 0, isPlaying = false,
        isDirty = false, lastSave = 0, endReached = false, statMs = 0, statWords = 0 }, S)
    self.i = math.max(1, math.min(startIndex or 1, math.max(n, 1)))
    self.savedChapter = book:chapterOf(self.i)
    return self
end

function S:index() return self.i end
function S:word() return self.book.words[self.i] or "" end
function S:playing() return self.isPlaying end
function S:atEnd() return self.endReached end
function S:dirty() return self.isDirty end

-- ppm efetivo da palavra atual: o escolhido, com o início suave (pela hora em que a palavra começou) e a
-- repetição lenta.
function S:effectiveWpm()
    local wpm, f = self.cfg.wpm, 1
    if self.cfg.softStart and self.playStart then
        local t = math.max(0, self.last - self.playStart)
        if t < M.SOFT_START_MS then f = M.SOFT_START_FROM + (1 - M.SOFT_START_FROM) * t / M.SOFT_START_MS end
    end
    if self.slowUntil then f = f * M.SLOW_FACTOR end
    if f == 1 then return wpm end
    return math.max(pacing.WPM_MIN, math.floor(wpm * f + 0.5))
end

-- Duração da palavra atual, memorizada até mudar a posição ou a configuração de ritmo. A pausa da virada de
-- página entra na última palavra da página e o cartão de capítulo na primeira do capítulo (o ritmo do Nano fica
-- intacto: as pausas são somadas por fora).
function S:duration()
    local c = self.cfg
    local pageDelay = c.pageDelayMs or 0
    local wpm = self:effectiveWpm()
    local card = (self.cardFor == self.i and not self.cardPaused) and M.CARD_MS or 0
    local key = self.i .. ":" .. wpm .. ":" .. c.longWordDelayMs .. ":" .. c.complexWordDelayMs .. ":"
        .. c.punctuationDelayMs .. ":" .. pageDelay .. ":" .. tostring(c.showImages) .. ":" .. card
    if self.durationKey ~= key then
        self.durationKey = key
        local pc = c
        if wpm ~= c.wpm then pc = setmetatable({ wpm = wpm }, { __index = c }) end
        local d = pacing.wordDurationMs(self.book.words[self.i], self.book.words[self.i + 1], pc) + card
        local k = self.book:pageStartsAt(self.i + 1)
        -- se a página nova começa com imagens, a parada nelas já é a pausa
        if k and k > 1 and not self:hasImagesAt(self.i + 1) then d = d + pageDelay end
        self.durationValue = d
    end
    return self.durationValue
end

-- A palavra i abre um capítulo que não é o primeiro?
function S:chapterStartsAt(i)
    local c = self.book:chapterOf(i)
    return c ~= nil and c > 1 and self.book.chapters[c].first == i
end

-- Capítulo cujo cartão está na tela agora (só ao avançar para ele), ou nil.
function S:cardChapter(now)
    if self.cardFor ~= self.i then return nil end
    if self.cardPaused or (self.isPlaying and now - self.last < M.CARD_MS) then return self.book:chapterOf(self.i) end
    return nil
end

-- A leitura parou sozinha no começo de um capítulo ("Pausar no fim do capítulo").
function S:pausedAtChapter() return self.cardPaused == true and self.cardFor == self.i end

-- Volta ao início da frase (ou da anterior, já no início) e lê essa frase a 75% do ppm.
function S:replaySlow(now)
    if self.n == 0 then return end
    local start = self.book:prevSentence(self.i)
    self:seek(start)
    local e = start
    while e < self.n and not self.book:endsSentence(e) do e = e + 1 end
    self:play(now)
    self.slowUntil = e
end

function S:isSlow() return self.slowUntil ~= nil end

-- Quanto da duração da palavra atual já passou (0 a 1); 0 parado. Divide palavras longas em pedaços.
function S:wordFraction(now)
    if not self.isPlaying or not self.last then return 0 end
    local d = self:duration()
    if d <= 0 then return 0 end
    return math.max(0, math.min(1, (now - self.last) / d))
end

-- Há quanto tempo a leitura está parada (math.huge se ainda não leu nesta sessão).
function S:pausedFor(now)
    if self.isPlaying then return 0 end
    if not self.pausedAt then return math.huge end
    return now - self.pausedAt
end

-- Tempo lendo (ms) e palavras avançadas desde a última chamada.
function S:takeReadingStats()
    local ms, words = self.statMs, self.statWords
    self.statMs, self.statWords = 0, 0
    return ms, words
end

-- Página em que a leitura acabou de entrar ao avançar, e quando (para o aviso). Saltos não contam.
function S:lastPageTurn()
    if self.pageTurn then return self.pageTurn.page, self.pageTurn.at end
    return nil
end

function S:hasImagesAt(at)
    return self.cfg.showImages and #self.book:imagesAt(at) > 0
end

-- Posição das imagens em que a leitura parou (as imagens ficam antes da palavra `at`), uma vez só.
function S:takeImageStop()
    local at = self.imageStop
    self.imageStop = nil
    return at
end

-- Depois de mostrar as imagens antes de `at`: segue lendo a partir de `at`; depois da última palavra, é o fim.
function S:continueAfterImages(at, now)
    if at <= self.n then
        self:seek(at)
        self:play(now)
        if self.cfg.chapterCard and self:chapterStartsAt(at) then self.cardFor = at end
        -- as imagens ficavam na virada de página: o aviso aparece ao voltar a ler
        local k = (self.cfg.pageDelayMs or 0) > 0 and self.book:pageStartsAt(at)
        if k and k > 1 then self.pageTurn = { page = self.book.pages[k], at = now } end
    else
        self.endImagesShown = true
        self.endReached = true
        self.isPlaying = false
    end
end

function S:play(now)
    if self.n == 0 then return end
    if self.endReached then -- recomeçar depois do fim volta ao início
        self.i = 1
        self.isDirty = true
        self.endImagesShown = false
    end
    self.endReached = false
    if self.i == 1 and not self.startImagesShown and self:hasImagesAt(1) then
        self.startImagesShown = true
        self.imageStop = 1
        self.isPlaying = false
        return
    end
    if self.cfg.resumeContext and not self.exactStart and self:pausedFor(now) >= M.RESUME_CONTEXT_MS then
        self:seek(self.book:sentenceStart(self.i))
    end
    self.exactStart = false
    if self.cardPaused then self.cardFor, self.cardPaused = nil, false end -- o cartão já ficou na tela
    self.isPlaying = true
    self.pendingPause = false
    self.last = now
    self.clockReset = false -- o relógio já começa agora
    self.playStart = now
    self.lastTick = now
end

function S:pause(now)
    self.isPlaying = false
    self.pendingPause = false
    self.pausedAt = now or self.lastTick or self.pausedAt
end

-- O sistema dormiu: pausa e conta a pausa como longa (o contexto aparece já e, ao continuar, a leitura volta ao
-- início da frase), porque o relógio monotônico não andou durante o sono.
function S:slept(now)
    self:pause(now)
    self.pausedAt = -math.huge
end

-- Modo da pausa pedida que ainda espera ("frase" ou "paragrafo"), ou nil.
function S:pausePending()
    if self.pendingPause == "paragrafo" then return "paragrafo" end
    if self.pendingPause then return "frase" end
    return nil
end

-- Pausa pedida pelo leitor. "frase" (padrão do Nano) termina a frase antes de parar; "paragrafo" (timer)
-- termina o parágrafo; um segundo pedido, ou o modo "imediata", para na hora.
function S:requestPause(now, mode)
    if not self.isPlaying then return end
    if mode == "imediata" or (self.pendingPause and mode ~= "paragrafo") then
        self:pause(now)
    elseif mode == "paragrafo" then
        self.pendingPause = self.pendingPause or "paragrafo"
    else
        self.pendingPause = true
    end
end

-- A pausa pedida acontece depois da palavra i?
function S:pauseDue(i)
    if self.pendingPause == "paragrafo" then
        return i >= self.n or self.book:paragraphOf(i + 1) ~= self.book:paragraphOf(i)
    end
    return self.book:endsSentence(i)
end

function S:toggle(now)
    if self.isPlaying then self:pause(now) else self:play(now) end
end

function S:update(now)
    if not self.isPlaying then return false end
    if self.lastTick then self.statMs = self.statMs + math.min(1000, math.max(0, now - self.lastTick)) end
    self.lastTick = now
    if self.clockReset then
        self.clockReset = false
        self.last = now
    end
    local changed = false
    for _ = 1, M.MAX_CATCH_UP do
        local d = self:duration()
        if d == 0 or now - self.last < d then break end
        self.last = self.last + d
        if self.i >= self.n then
            self.isPlaying = false
            if not self.endImagesShown and self:hasImagesAt(self.n + 1) then
                self.imageStop = self.n + 1
            else
                self.endReached = true
            end
            return changed
        end
        if self.pendingPause and self:pauseDue(self.i) then
            self:pause(now)
            return changed
        end
        if self:hasImagesAt(self.i + 1) then
            self:pause(now)
            self.imageStop = self.i + 1
            return changed
        end
        self.i = self.i + 1
        self.isDirty = true
        self.statWords = self.statWords + 1
        changed = true
        if self.slowUntil and self.i > self.slowUntil then self.slowUntil = nil end
        local k = (self.cfg.pageDelayMs or 0) > 0 and self.book:pageStartsAt(self.i)
        if k and k > 1 then self.pageTurn = { page = self.book.pages[k], at = now } end
        if self:chapterStartsAt(self.i) then
            if self.cfg.chapterPause then
                self.cardFor, self.cardPaused = self.i, true
                self:pause(now)
                return changed
            elseif self.cfg.chapterCard then
                self.cardFor = self.i
            end
        end
    end
    if now - self.last >= self:duration() then self.last = now end
    return changed
end

function S:seek(i)
    if self.n == 0 then return false end
    self.exactStart = false
    i = math.max(1, math.min(i, self.n))
    local moved = i ~= self.i
    self.i = i
    self.endReached = false
    self.clockReset = true
    self.cardFor, self.cardPaused, self.slowUntil = nil, false, nil
    if moved then self.isDirty = true end
    return moved
end

-- Vai à palavra que o leitor escolheu (cursor da página, palavra a palavra na pausa): a próxima leitura começa
-- exatamente nela, sem voltar ao começo da frase.
function S:seekExact(i)
    local moved = self:seek(i)
    self.exactStart = true
    return moved
end

function S:sentence(dir)
    if dir < 0 then return self:seek(self.book:prevSentence(self.i)) end
    return self:seek(self.book:nextSentence(self.i))
end

-- ReadingLoop::seekParagraph: vai ao início do parágrafo atual ± dir.
function S:paragraph(dir)
    local starts = self.book.paraStarts
    if #starts == 0 or dir == 0 then return false end
    local p = self.book:paragraphOf(self.i)
    local target = math.max(1, math.min(#starts, p + dir))
    if target == p then return false end
    return self:seek(starts[target])
end

-- Próximo capítulo; para trás, volta ao início do atual e, se já estiver nele, ao anterior.
function S:chapter(dir)
    local chapters = self.book.chapters
    if #chapters == 0 or dir == 0 then return false end
    local c = self.book:chapterOf(self.i) or 0
    if dir < 0 and c > 0 and self.i > chapters[c].first then return self:seek(chapters[c].first) end
    local target = math.max(1, math.min(#chapters, c + dir))
    if target == c then return false end
    return self:seek(chapters[target].first)
end

function S:adjustWpm(delta)
    local wpm = pacing.adjustWpm(self.cfg.wpm, delta)
    if wpm ~= self.cfg.wpm then
        self.cfg.wpm = wpm
        self.isDirty = true
    end
    return wpm
end

function S:progress()
    if self.n == 0 then return 0 end
    return self.i / self.n
end

function S:remainingMs()
    return (self.n - self.i) * math.floor(60000 / self.cfg.wpm)
end

-- Posição (0..1) dentro do capítulo da palavra atual; antes do primeiro capítulo, dentro desse trecho; sem
-- capítulos, o progresso do livro.
function S:chapterProgress()
    local chapters = self.book.chapters
    if #chapters == 0 then return self:progress() end
    local c = self.book:chapterOf(self.i)
    local first = c and chapters[c].first or 1
    local nextChapter = chapters[(c or 0) + 1]
    local last = nextChapter and (nextChapter.first - 1) or self.n
    if last < first then return 1 end
    return (self.i - first + 1) / (last - first + 1)
end

-- Tempo das palavras que faltam até o fim do capítulo atual (ou do livro, no último).
function S:chapterRemainingMs()
    local chapters = self.book.chapters
    local c = self.book:chapterOf(self.i)
    local nextChapter = chapters[(c or 0) + 1]
    local last = nextChapter and (nextChapter.first - 1) or self.n
    return math.max(0, last - self.i) * math.floor(60000 / self.cfg.wpm)
end

function S:shouldSave(now)
    if not self.isDirty then return false end
    if not self.isPlaying then return true end
    if now - self.lastSave >= M.SAVE_INTERVAL_MS then return true end
    return self.book:chapterOf(self.i) ~= self.savedChapter
end

function S:saved(now)
    self.isDirty = false
    self.lastSave = now
    self.savedChapter = self.book:chapterOf(self.i)
end

return M
