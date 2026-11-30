-- Leitura RSVP: uma palavra por vez, com o centro da letra de foco na âncora.
local bookmarks = require("bookmarks")
local draw = require("draw")
local pacing = require("pacing")
local paging = require("paging")
local relocate = require("relocate")
local session = require("session")
local stats = require("stats")
local storelib = require("store")
local utf8util = require("utf8util")
local vocab = require("vocab")

local M = {}
M.__index = M

M.MAX_WORD_WIDTH = draw.W - 2 * draw.MARGIN -- 600 px
M.MIN_FONT = 16
M.WORD_CENTER_Y = 228
M.BATTERY_WARNING_MS = 4000
M.LEVEL_MS = 1500
M.SUMMARY_MIN_MS = 60000 -- resumo da sessão só depois de 1 min lendo
M.WPM_FEEDBACK_MS = 1500
M.PAGE_NOTICE_MS = 1500
M.TOAST_MS = 1500
M.PEEK_MS = 350 -- segurar X por mais que isso espia o parágrafo em vez de abrir a página
M.CONTEXT_FONT = 22
M.CONTEXT_MAX_WORDS = 80

function M.new(item, book)
    return setmetatable({ item = item, book = book }, M)
end

function M:enter()
    local cfg, store = self.ctx.cfg, self.ctx.store
    local p = store:loadProgress(self.item.key)
    if p and type(p.wpm) == "number" then cfg.wpm = math.max(pacing.WPM_MIN, math.min(pacing.WPM_MAX, p.wpm)) end
    local index = p and p.index or 1
    if p and (p.cacheVersion or 1) < storelib.CACHE_VERSION then
        -- progresso de um cache antigo: o livro reprocessado pode ter menos palavras
        index = relocate.index(self.item.oldWords, p.index, p.count, self.book)
    end
    self.item.oldWords = nil
    self.finished = (p and p.finished == true) or false
    self.dictLang = p and (p.dictLang == "pt" or p.dictLang == "en") and p.dictLang or nil
    if cfg.resumeContext then index = self.book:sentenceStart(index) end -- retoma do começo da frase
    self.session = session.new(self.book, cfg, index)
    self.marks = bookmarks.load(store.dir, self.item.key)
    self.vocab = vocab.load(store.dir, self.item.key)
    self.sessionMs, self.sessionWords, self.timerMs = 0, 0, 0
    self.startChapter = self.book:chapterOf(index)
    cfg.lastBook = self.item.rel
    store:saveConfig(cfg)
    self:save(self.ctx.now())
end

-- Rótulo do total de páginas para os detalhes: "624" (impressas) ou "~412" (virtuais), ou nil.
function M.pagesLabel(book)
    local last = book.pages[#book.pages]
    if not last then return nil end
    return (last.kind == "virtual" and "~" or "") .. last.label
end

-- Palavra achada no painel Consultar: entra (ou sobe) na lista de palavras do livro.
function M:addWord(res, lang, word, index)
    local e = res.entries[1]
    if not e then return end
    vocab.add(self.vocab, { head = e.head, word = word, lang = lang, index = index, time = os.time(),
        sense = vocab.firstSense(e.text) })
    self:saveVocab()
end

function M:saveVocab()
    local book = self.book
    vocab.save(self.ctx.store.dir, self.item.key, self.vocab, {
        title = book.title ~= "" and book.title or self.item.title, author = book.author or "",
        label = function(i) return require("navigate_screen").place(book, i) end,
    })
end

-- Idioma do dicionário do livro: o gravado no progresso ou, na primeira consulta, o do texto.
function M:dictLanguage()
    if not self.dictLang then self.dictLang = require("dictionary").detect(self.book.words, 3000) end
    return self.dictLang
end

function M:setDictLanguage(lang)
    self.dictLang = lang
    self:save(self.ctx.now())
end

-- Rótulo da página da palavra i: "89" (impressa), "~12" (virtual) ou nil (antes da primeira ou sem páginas).
function M.currentPageLabel(book, i)
    local k = book:pageOf(i)
    if not k then return nil end
    local page = book.pages[k]
    return (page.kind == "virtual" and "~" or "") .. page.label
end

function M:save(now)
    local s, book = self.session, self.book
    if s:atEnd() then self.finished = true end
    self.ctx.store:saveProgress(self.item.key, { index = s:index(), wpm = self.ctx.cfg.wpm, lastRead = os.time(),
        title = book.title ~= "" and book.title or self.item.title, count = book:count(),
        cacheVersion = storelib.CACHE_VERSION, author = book.author or "", remainingMs = s:remainingMs(),
        finished = self.finished, chapters = #book.chapters, pagesLabel = M.pagesLabel(book), images = #book.images,
        pageLabel = M.currentPageLabel(book, s:index()), dictLang = self.dictLang })
    s:saved(now)
end

-- "Nesta leitura: 24 min · 7.200 palavras · cap. 3–5" (sem capítulo se o livro não tem).
function M.summaryText(ms, words, c1, c2)
    local text = "Nesta leitura: " .. math.max(1, math.floor(ms / 60000 + 0.5)) .. " min · "
        .. stats.thousands(words) .. " palavras"
    if c1 and c2 then text = text .. " · cap. " .. (c1 == c2 and c1 or (c1 .. "–" .. c2)) end
    return text
end

function M:leave()
    self.session:pause()
    self.ctx.readingNow = false
    local now = self.ctx.now()
    self:collectStats()
    self:save(now)
    self.ctx.store:saveConfig(self.ctx.cfg)
    if self.ctx.stats then self.ctx.stats:save() end
    if self.sessionMs >= M.SUMMARY_MIN_MS and not self.ctx.direct then
        self.ctx.sessionSummary = M.summaryText(self.sessionMs, self.sessionWords, self.startChapter,
            self.book:chapterOf(self.session:index()))
    end
end

-- Tempo lendo e palavras desde a última vez: para o resumo, o timer e as estatísticas do dia.
function M:collectStats()
    local ms, words = self.session:takeReadingStats()
    if ms == 0 and words == 0 then return end
    self.sessionMs, self.sessionWords = self.sessionMs + ms, self.sessionWords + words
    self.timerMs = self.timerMs + ms
    if self.ctx.stats then self.ctx.stats:add(stats.day(os.time()), ms, words) end
end

-- Timer de leitura: ao chegar, pede pausa no fim do parágrafo; ao continuar, a contagem recomeça.
function M:checkTimer(now)
    local s, minutes = self.session, self.ctx.cfg.readingTimerMin or 0
    if self.timerHit then
        if not s:playing() then self.timerStopped = true
        elseif self.timerStopped then self.timerHit, self.timerStopped, self.timerMs = false, false, 0 end
    elseif minutes > 0 and s:playing() and self.timerMs >= minutes * 60000 then
        s:requestPause(now, "paragrafo")
        self.timerHit = true
    end
end

-- Aviso do timer enquanto a leitura está parada por ele, ou nil.
function M:timerNote()
    if self.timerHit and not self.session:playing() then
        return (self.ctx.cfg.readingTimerMin or 0) .. " min de leitura · A continua"
    end
    return nil
end

-- Grava as marcas do livro e o texto legível delas.
function M:saveMarks()
    local book = self.book
    bookmarks.save(self.ctx.store.dir, self.item.key, self.marks, {
        title = book.title ~= "" and book.title or self.item.title, author = book.author or "",
        label = function(i) return require("navigate_screen").place(book, i) end,
    })
end

-- A frase da palavra atual está marcada?
function M:marked()
    return bookmarks.find(self.marks, self.book:sentenceStart(self.session:index())) ~= nil
end

-- Outra tela entrou por cima: pausa e grava.
function M:cover()
    self.xDownAt, self.peeking, self.peekView = nil, false, nil
    self.session:pause()
    self.ctx.readingNow = false
    self:save(self.ctx.now())
end

-- Muda sozinha agora: lendo, esperando o X segurado virar espiada, ou com o aviso de página. O contexto ao retomar
-- aparece no redesenho de cada segundo.
function M:busy(now)
    if self.session:playing() then return true end
    if self.xDownAt and not self.peeking then return true end
    return M.pageNotice(self.session, now) ~= nil
end

-- O sistema dormiu (botão de energia ou descanso): a leitura fica pausada, com o contexto na tela.
function M:wake()
    self.xDownAt, self.peeking, self.peekView = nil, false, nil
    self.session:slept(self.ctx.now())
    self.ctx.readingNow = false
end

-- Antes de suspender ou desligar: o tempo lido e o progresso.
function M:persist()
    self:collectStats()
    self:save(self.ctx.now())
end

function M:update(now)
    local s = self.session
    if self.xDownAt and not self.peeking and now - self.xDownAt >= M.PEEK_MS then
        -- X segurado: pausa e mostra o parágrafo por cima até soltar
        self.peeking = true
        s:pause(now)
        local view = require("page_screen").new(self, { peek = true })
        view.ctx = self.ctx
        view:enter()
        self.peekView = view
    end
    s:update(now)
    self.ctx.readingNow = s:playing()
    self:collectStats()
    self:checkTimer(now)
    if s:atEnd() and not self.finishRecorded then
        -- chegou ao fim: livro terminado no progresso e nas estatísticas
        self.finishRecorded, self.finished = true, true
        local title = self.book.title ~= "" and self.book.title or self.item.title
        if self.ctx.stats then self.ctx.stats:finish(self.item.key, title, os.time()); self.ctx.stats:save() end
        self:save(now)
    end
    self:batteryCheck(now)
    local at = s:takeImageStop()
    if at then
        -- a leitura parou antes das imagens: grava a palavra anterior e mostra as imagens
        self:save(now)
        self.app:push(require("image_screen").new({ images = self.book:imagesAt(at), total = #self.book.images,
            bookPath = self.item.path, onDone = function() s:continueAfterImages(at, self.ctx.now()) end }))
        return
    end
    if s:shouldSave(now) then
        self:save(now)
        if self.ctx.stats and self.ctx.stats.dirty then self.ctx.stats:save() end
    end
end

function M:showToast(text, now)
    self.toast = { text = text, untilT = now + M.TOAST_MS }
end

-- Notas da frase anterior até a palavra i (as que o leitor acabou de passar), na ordem do texto.
function M.notesNear(book, i)
    local start = book:sentenceStart(i)
    if start > 1 then start = book:sentenceStart(start - 1) end
    return book:notesIn(start, i)
end

-- Corta uma palavra larga demais em pedaços que cabem em maxW, com hífen no fim de cada um menos o último. O
-- corte prefere um hífen da própria palavra e, quando dá, divide em pedaços de tamanho parecido.
function M.splitWord(font, word, maxW)
    if font:getWidth(word) <= maxW then return { word } end
    local function greedy(limit)
        local parts, rest = {}, word
        while font:getWidth(rest) > limit do
            local cut, hyphenCut
            for pos in utf8util.iter(rest) do
                if pos > 1 then
                    local prefix = rest:sub(1, pos - 1)
                    local own = prefix:sub(-1) == "-"
                    if font:getWidth(own and prefix or (prefix .. "-")) > limit then break end
                    cut = pos - 1
                    if own then hyphenCut = cut end
                end
            end
            if not cut then -- nem uma letra cabe: vai uma por pedaço
                local _, nxt = utf8util.decodeAt(rest, 1)
                cut = nxt - 1
            end
            if hyphenCut and hyphenCut * 3 >= cut then cut = hyphenCut end
            local piece = rest:sub(1, cut)
            parts[#parts + 1] = piece:sub(-1) == "-" and piece or (piece .. "-")
            rest = rest:sub(cut + 1)
        end
        parts[#parts + 1] = rest
        return parts
    end
    local parts = greedy(maxW)
    local n = #parts
    if n > 1 then
        local even = greedy(math.min(maxW, math.ceil(font:getWidth(word) / n) + 2 * font:getWidth("-")))
        if #even == n then parts = even end
    end
    return parts
end

-- Pedaço mostrado quando `frac` da duração da palavra já passou: cada um fica duração / n na tela.
function M.chunkAt(n, frac)
    return math.max(1, math.min(n, math.floor(frac * n) + 1))
end

-- Pedaços da palavra i no tamanho escolhido, memorizados enquanto a palavra e a fonte não mudam.
function M:chunks(font, i, word)
    local c = self.chunkCache
    if not (c and c.i == i and c.font == font and c.word == word) then
        c = { i = i, font = font, word = word, parts = M.splitWord(font, word, M.MAX_WORD_WIDTH) }
        self.chunkCache = c
    end
    return c.parts
end

-- Rótulo da página em que a leitura entrou há menos de 1,5 s ("p. 89", "~p. 12"), ou nil.
function M.pageNotice(s, now)
    local page, at = s:lastPageTurn()
    if page and now - at < M.PAGE_NOTICE_MS then return paging.label(page) end
    return nil
end

function M:button(name, rep, now)
    local s, cfg = self.session, self.ctx.cfg
    if name == "a" then
        if cfg.aButton == "segurar" then
            if not rep and not s:playing() then s:play(now) end
        elseif s:playing() then s:requestPause(now, cfg.pauseMode) else s:play(now) end
    elseif name == "up" or name == "down" then
        s:adjustWpm(name == "up" and 1 or -1)
        self.wpmUntil = now + M.WPM_FEEDBACK_MS
    elseif (name == "rleft" or name == "rright") and not s:playing() then
        s:seekExact(s:index() + (name == "rright" and 1 or -1)) -- pausado: uma palavra
    elseif name == "left" then s:sentence(-1)
    elseif name == "right" then s:sentence(1)
    elseif name == "l1" then s:paragraph(-1)
    elseif name == "r1" then s:paragraph(1)
    elseif name == "l2" then s:chapter(-1)
    elseif name == "r2" then s:chapter(1)
    elseif name == "x" and not rep then self.xDownAt, self.xWasPlaying = now, s:playing()
    elseif name == "y" and not rep then self.app:push(require("navigate_screen").new(self))
    elseif name == "select" and self.book:count() > 0 then
        local added = bookmarks.toggle(self.marks, self.book, s:index(), os.time())
        self:saveMarks()
        self:showToast(added and "Marcado" or "Marca removida", now)
    elseif name == "r3" and not rep then
        if s:playing() then s:pause(now) end
        local i = s:index()
        local notes = M.notesNear(self.book, i)
        self.app:push(require("lookup_screen").new({ word = self.book.words[i] or "",
            notes = #notes > 0 and notes or nil, noteStart = #notes, -- a nota mais recente primeiro
            lang = self:dictLanguage(), onLang = function(lang) self:setDictLanguage(lang) end,
            onFound = function(res, lang) self:addWord(res, lang, self.book.words[i], i) end }))
    elseif name == "l3" and not rep then s:replaySlow(now)
    elseif name == "select+up" or name == "select+down" then
        local b = self.ctx.brightness
        local pct = b and b:step(name == "select+up" and 1 or -1)
        if pct then
            self.level = { text = "Brilho " .. pct .. "%", frac = pct / 100, untilT = now + M.LEVEL_MS }
        else
            self:showToast("Brilho não disponível aqui", now)
        end
    elseif name == "selecthold" then self.showControls = true
    elseif name == "start" then self.app:push(require("settings_screen").new())
    elseif name == "b" then self.app:pop()
    end
end

-- Soltar: o toque em X abre a página; soltar X depois de espiar volta (e continua, se lia); no modo
-- "Segurar para ler", soltar A pausa na hora.
function M:release(name, now)
    local s = self.session
    if name == "select" then self.showControls = false end
    if name == "a" and self.ctx.cfg.aButton == "segurar" then
        if s:playing() then s:pause(now) end
    elseif name == "x" and self.xDownAt then
        self.xDownAt = nil
        if self.peeking then
            self.peeking, self.peekView = false, nil
            if self.xWasPlaying then s:play(now) end
        else
            self.app:push(require("page_screen").new(self))
        end
    end
end

-- Texto da frase anterior à da palavra i (o contexto mostrado ao retomar), ou "".
function M.contextText(book, i)
    local start = book:sentenceStart(i)
    if start <= 1 then return "" end
    local prev = math.max(book:sentenceStart(start - 1), start - M.CONTEXT_MAX_WORDS)
    return table.concat(book.words, " ", prev, start - 1)
end

-- "22 min", "1h05" (no mínimo 1 min).
function M.minutesText(ms)
    local minutes = math.max(1, math.ceil(ms / 60000))
    if minutes >= 60 then return string.format("%dh%02d", math.floor(minutes / 60), minutes % 60) end
    return minutes .. " min"
end

-- "Capítulo 4 de 22 · 22 min": o tempo do capítulo no ppm atual.
function M.cardLine(c, total, ms)
    return string.format("Capítulo %d de %d · %s", c, total, M.minutesText(ms))
end

-- ===== desenho =====

-- Fonte da palavra: o tamanho escolhido, reduzido em passos de 8 px até a palavra caber.
function M.wordFont(cfg, word)
    local size = cfg.fontSize
    local f = draw.font(cfg.font, size)
    while size > M.MIN_FONT and f:getWidth(word) > M.MAX_WORD_WIDTH do
        size = math.max(M.MIN_FONT, size - 8)
        f = draw.font(cfg.font, size)
    end
    return f
end

-- Partes da palavra (antes, foco, depois) e o x onde desenhá-la para o foco cair em anchorX.
function M.layoutWord(font, word, anchorX)
    local focus = pacing.focusOffset(word) or 1
    local _, after = utf8util.decodeAt(word, focus)
    local pre, fch, post = word:sub(1, focus - 1), word:sub(focus, after - 1), word:sub(after)
    local center = font:getWidth(pre .. fch) - font:getWidth(fch) / 2
    local x = anchorX - center
    local w = font:getWidth(word)
    if x + w > draw.W - draw.MARGIN then x = draw.W - draw.MARGIN - w end
    if x < draw.MARGIN then x = draw.MARGIN end
    return pre, fch, post, math.floor(x + 0.5)
end

-- Com bateria fraca grava o progresso e avisa por 4 s (a bateria relê a cada 10 s).
function M:batteryCheck(now)
    local b = self.ctx.battery
    local warning = b and b:update(now, os.time())
    if warning then
        self:save(now)
        self.toast = { text = warning, untilT = now + M.BATTERY_WARNING_MS }
    end
end

-- B volta à biblioteca; aberto direto pelo ES, B sai do app.
function M.backLabel(ctx) return ctx.direct and "sair" or "voltar" end

local remaining = stats.remaining
M.remaining = remaining

-- "sempre", "pausado" (só com a leitura parada) ou "nunca".
function M.visible(setting, playing)
    if setting == "sempre" then return true end
    if setting == "nunca" then return false end
    return not playing
end

function M.footerText(cfg, s)
    if cfg.footer == "capitulo" then
        local ms = s:chapterRemainingMs()
        return ms < 60000 and "fim do capítulo" or (remaining(ms):gsub("^faltam ", "") .. " no capítulo")
    elseif cfg.footer == "livro" then
        return remaining(s:remainingMs())
    end
    if cfg.progressBar == "capitulo" then return math.floor(s:chapterProgress() * 100) .. "% do capítulo" end
    return math.floor(s:progress() * 100) .. "%"
end

-- Fração da barra de progresso: do livro inteiro ou do capítulo atual.
function M.barFraction(cfg, s)
    return cfg.progressBar == "capitulo" and s:chapterProgress() or s:progress()
end

function M:drawTop(t, now, playing)
    local cfg = self.ctx.cfg
    local f = draw.ui(16)
    local right = draw.W - draw.MARGIN
    if M.visible(cfg.showStatus, playing) then
        local clock = os.date("%H:%M")
        right = right - f:getWidth(clock)
        draw.print(f, clock, right, 14, t.subtle)
        local b = self.ctx.battery
        local pct = b and b:pct()
        if pct then
            right = right - 12 - 34
            draw.battery(right, 16, pct, t, b:charging() and "charging" or (b:full() and "full" or nil))
            if not playing then
                local est = b:estimateText()
                local label = math.floor(pct) .. "%" .. (est and (" · " .. est) or "")
                right = right - 8 - f:getWidth(label)
                draw.print(f, label, right, 14, t.subtle)
            end
        end
    end
    if M.visible(cfg.showChapter, playing) then
        local title = self.book.title ~= "" and self.book.title or self.item.title
        local c = self.book:chapterOf(self.session:index())
        if c then title = title .. " · " .. self.book.chapters[c].title end
        draw.text(f, title, draw.MARGIN, 14, right - draw.MARGIN - 16, "left", t.subtle)
    end
end

function M:drawBottom(t, playing, now)
    local s, cfg = self.session, self.ctx.cfg
    local f = draw.ui(16)
    local y = draw.H - 32
    local textW = 0
    local notice = M.pageNotice(s, now) or (s:isSlow() and "devagar" or nil)
    if M.visible(cfg.showProgress, playing) then
        local text = notice or M.footerText(cfg, s)
        textW = f:getWidth(text)
        draw.print(f, text, draw.W - draw.MARGIN - textW, y, t.subtle)
        local bx = draw.MARGIN + (playing and 0 or (f:getWidth("1000 ppm") + 16))
        local bw = draw.W - draw.MARGIN - textW - 16 - bx
        draw.progressBar(bx, y + f:getHeight() / 2 - 1, bw, 3, M.barFraction(cfg, s), t)
    elseif notice then -- o aviso de página aparece mesmo com o progresso oculto
        draw.print(f, notice, draw.W - draw.MARGIN - f:getWidth(notice), y, t.subtle)
    end
    if not playing then draw.print(f, cfg.wpm .. " ppm", draw.MARGIN, y, t.subtle) end
end

-- Palavras do mesmo parágrafo antes/depois da atual que cabem entre `limit` e a palavra.
function M:phantoms(font, x, w)
    local s, book = self.session, self.book
    local i = s:index()
    local first, last = book:paragraphRange(book:paragraphOf(i))
    local space = font:getWidth(" ")
    local before, k, avail = {}, i - 1, x - space - draw.MARGIN
    while k >= first do
        local ww = font:getWidth(book.words[k])
        if ww > avail then break end
        table.insert(before, 1, book.words[k])
        avail = avail - ww - space
        k = k - 1
    end
    local after = {}
    k, avail = i + 1, draw.W - draw.MARGIN - (x + w + space)
    while k <= last do
        local ww = font:getWidth(book.words[k])
        if ww > avail then break end
        after[#after + 1] = book.words[k]
        avail = avail - ww - space
        k = k + 1
    end
    return table.concat(before, " "), table.concat(after, " "), space
end

-- Fita de marcador pendurada no canto superior direito (a frase atual está marcada).
function M:drawRibbon(t)
    local x, w, h = draw.W - 17, 12, 26
    draw.color(t.accent)
    love.graphics.polygon("fill", x, 0, x + w, 0, x + w, h, x + w / 2, h - 6, x, h)
end

-- Cartão de capítulo no lugar da palavra: o título (até 3 linhas) e "Capítulo 4 de 22 · 22 min".
function M:drawCard(t, c, cy)
    local cfg, s = self.ctx.cfg, self.session
    local chapter = self.book.chapters[c]
    local f = draw.font(cfg.font, math.min(cfg.fontSize, 40))
    local w = draw.W - 2 * draw.MARGIN - 40
    local lines = draw.wrap(f, chapter.title ~= "" and chapter.title or ("Capítulo " .. c), w)
    if #lines > 3 then lines = { lines[1], lines[2], table.concat(lines, " ", 3) } end
    local lh = math.floor(f:getHeight() * 1.15)
    local sub = draw.ui(18)
    local y = math.floor(cy - (#lines * lh + 16 + sub:getHeight()) / 2)
    for k, line in ipairs(lines) do
        draw.text(f, line, draw.MARGIN + 20, y + (k - 1) * lh, w, "center", t.foreground)
    end
    y = y + #lines * lh + 16
    draw.text(sub, M.cardLine(c, #self.book.chapters, s:chapterRemainingMs()), draw.MARGIN, y,
        draw.W - 2 * draw.MARGIN, "center", t.muted)
    if s:pausedAtChapter() then
        draw.text(sub, "A continua", draw.MARGIN, y + sub:getHeight() + 14, draw.W - 2 * draw.MARGIN, "center", t.accent)
    end
end

-- A frase anterior, apagada, acima da palavra (as últimas 3 linhas, terminando em `bottom`).
function M:drawContext(t, bottom)
    local text = M.contextText(self.book, self.session:index())
    if text == "" then return end
    local f = draw.font(self.ctx.cfg.font, M.CONTEXT_FONT)
    local lines = draw.wrap(f, text, draw.W - 2 * draw.MARGIN)
    local lh = math.floor(f:getHeight() * 1.3)
    for k = math.max(1, #lines - 2), #lines do
        draw.text(f, lines[k], draw.MARGIN, bottom - (#lines - k + 1) * lh, draw.W - 2 * draw.MARGIN, "center", t.subtle)
    end
end

function M:draw()
    local t, cfg, s = self.ctx.theme(), self.ctx.cfg, self.session
    local now = self.ctx.now()
    local playing = s:playing()
    love.graphics.clear(t.background)
    self:drawTop(t, now, playing)

    local i = s:index()
    local word = s:word()
    local font = M.wordFont(cfg, word)
    if playing and cfg.longWords == "dividir" then
        -- lendo, a palavra que não cabe no tamanho escolhido aparece em pedaços; parada, inteira e diminuída
        local full = draw.font(cfg.font, cfg.fontSize)
        if full:getWidth(word) > M.MAX_WORD_WIDTH then
            local parts = self:chunks(full, i, word)
            font, word = full, parts[M.chunkAt(#parts, s:wordFraction(now))]
        end
    end
    local anchorX = math.floor(draw.W * cfg.anchor / 100 + 0.5)
    local fh = font:getHeight()
    local cy = M.WORD_CENTER_Y
    local wordY = math.floor(cy - fh / 2 + 0.5)
    local half = math.max(fh / 2 + 10, 40)
    love.graphics.setLineWidth(2)
    local card = s:cardChapter(now)
    if card then
        self:drawCard(t, card, cy)
    elseif cfg.guides == "linhas" then
        draw.color(t.guide)
        love.graphics.line(draw.MARGIN, cy - half, draw.W - draw.MARGIN, cy - half)
        love.graphics.line(draw.MARGIN, cy + half, draw.W - draw.MARGIN, cy + half)
    end
    if not card and cfg.guides ~= "nenhuma" then
        draw.color(cfg.guides == "linhas" and t.guideFocus or t.guide)
        love.graphics.line(anchorX, cy - half, anchorX, cy - half + 12)
        love.graphics.line(anchorX, cy + half - 12, anchorX, cy + half)
    end

    if not card and not playing and not s:atEnd() and cfg.resumeContext
        and s:pausedFor(now) >= session.RESUME_CONTEXT_MS then
        self:drawContext(t, cy - half - 14)
    end

    if word ~= "" and not card then
        local pre, fch, post, x = M.layoutWord(font, word, anchorX)
        if not playing and cfg.phantomWords then
            local before, after, space = self:phantoms(font, x, font:getWidth(word))
            love.graphics.setFont(font)
            draw.color(t.phantom)
            if before ~= "" then love.graphics.print(before, x - space - font:getWidth(before), wordY) end
            if after ~= "" then love.graphics.print(after, x + font:getWidth(word) + space, wordY) end
        end
        local fg, focus = t.foreground, cfg.focusHighlight and t.accent or t.foreground
        local italic = self.book:isItalic(i)
        love.graphics.setColor(1, 1, 1, 1)
        draw.wordPrint(font, { fg, pre, focus, fch, fg, post }, x, wordY, italic)
        if #self.book:notesIn(i, i) > 0 then
            draw.noteDot(x + font:getWidth(word) + (italic and fh * 0.1 or 0), wordY, fh, t)
        end
    end

    local note
    local pending = s:pausePending()
    if card then note = nil
    elseif s:atEnd() then note = "Fim do livro · A recomeça"
    elseif self:timerNote() then note = self:timerNote()
    elseif pending then note = pending == "paragrafo" and "pausa no fim do parágrafo" or "pausa no fim da frase"
    elseif playing and self.wpmUntil and now < self.wpmUntil then note = cfg.wpm .. " ppm" end
    if note then draw.text(draw.ui(18), note, draw.MARGIN, cy + half + 22, draw.W - 2 * draw.MARGIN, "center", t.muted) end

    if not playing then
        local hints = { { "A", "ler" }, { "X", "página" }, { "Y", "navegar" } }
        hints[#hints + 1] = { "R3", "consultar" }
        hints[#hints + 1] = { "Start", "ajustes" }
        hints[#hints + 1] = { "B", M.backLabel(self.ctx) }
        draw.hints(hints, t, draw.H - 70)
    end
    self:drawBottom(t, playing, now)
    if self:marked() then self:drawRibbon(t) end
    if self.toast and now < self.toast.untilT then draw.toast(self.toast.text, t) end
    if self.level and now < self.level.untilT then draw.level(self.level.text, self.level.frac, t) end
    if self.peeking and self.peekView then self.peekView:draw() end
    if self.showControls then require("controls_screen").drawMap(t) end
end

return M
