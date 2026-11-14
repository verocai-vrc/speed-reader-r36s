-- Sessão de leitura: posição, relógio e navegação sobre um Book. Porta ReadingLoop::update do Nano,
-- com recuperação de até 4 palavras por quadro e realinhamento do relógio depois disso.
local pacing = require("pacing")

local M = {}
local S = {}
S.__index = S

M.MAX_CATCH_UP = 4
M.SAVE_INTERVAL_MS = 10000

function M.new(book, cfg, startIndex)
    local n = book:count()
    local self = setmetatable({ book = book, cfg = cfg, n = n, i = 1, last = 0, isPlaying = false,
        isDirty = false, lastSave = 0, endReached = false }, S)
    self.i = math.max(1, math.min(startIndex or 1, math.max(n, 1)))
    self.savedChapter = book:chapterOf(self.i)
    return self
end

function S:index() return self.i end
function S:word() return self.book.words[self.i] or "" end
function S:playing() return self.isPlaying end
function S:atEnd() return self.endReached end
function S:dirty() return self.isDirty end

-- Duração da palavra atual, memorizada até mudar a posição ou a configuração de ritmo.
function S:duration()
    local c = self.cfg
    local key = self.i .. ":" .. c.wpm .. ":" .. c.longWordDelayMs .. ":" .. c.complexWordDelayMs .. ":"
        .. c.punctuationDelayMs
    if self.durationKey ~= key then
        self.durationKey = key
        self.durationValue = pacing.wordDurationMs(self.book.words[self.i], self.book.words[self.i + 1], c)
    end
    return self.durationValue
end

function S:play(now)
    if self.n == 0 then return end
    if self.endReached then -- recomeçar depois do fim volta ao início
        self.i = 1
        self.isDirty = true
    end
    self.endReached = false
    self.isPlaying = true
    self.pendingPause = false
    self.last = now
end

function S:pause()
    self.isPlaying = false
    self.pendingPause = false
end

function S:pausePending() return self.pendingPause == true end

-- Pausa pedida pelo leitor. "frase" (padrão do Nano) termina a frase antes de parar; um segundo
-- pedido, ou o modo "imediata", para na hora.
function S:requestPause(now, mode)
    if not self.isPlaying then return end
    if mode == "imediata" or self.pendingPause then
        self:pause(now)
    else
        self.pendingPause = true
    end
end

function S:toggle(now)
    if self.isPlaying then self:pause(now) else self:play(now) end
end

function S:update(now)
    if not self.isPlaying then return false end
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
            self.endReached = true
            return changed
        end
        if self.pendingPause and self.book:endsSentence(self.i) then
            self:pause(now)
            return changed
        end
        self.i = self.i + 1
        self.isDirty = true
        changed = true
    end
    if now - self.last >= self:duration() then self.last = now end
    return changed
end

function S:seek(i)
    if self.n == 0 then return false end
    i = math.max(1, math.min(i, self.n))
    local moved = i ~= self.i
    self.i = i
    self.endReached = false
    self.clockReset = true
    if moved then self.isDirty = true end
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
