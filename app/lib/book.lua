-- Livro carregado: palavras, inícios de parágrafo e capítulos (índices 1-based).
local pacing = require("pacing")

local Book = {}
Book.__index = Book

local M = {}

function M.wrap(t)
    t.title = t.title or ""
    t.author = t.author or ""
    t.words = t.words or {}
    t.paraStarts = t.paraStarts or {}
    t.chapters = t.chapters or {}
    return setmetatable(t, Book)
end

function Book:count() return #self.words end

-- Maior índice k de `list` com list[k] (ou list[k].first) <= i; 0 se nenhum.
local function lastAtOrBefore(list, i, field)
    local lo, hi, found = 1, #list, 0
    while lo <= hi do
        local mid = math.floor((lo + hi) / 2)
        local v = field and list[mid][field] or list[mid]
        if v <= i then found, lo = mid, mid + 1 else hi = mid - 1 end
    end
    return found
end

function Book:paragraphOf(i)
    return math.max(1, lastAtOrBefore(self.paraStarts, i))
end

function Book:paragraphRange(p)
    local first = self.paraStarts[p] or 1
    local nxt = self.paraStarts[p + 1]
    return first, nxt and (nxt - 1) or #self.words
end

function Book:paragraphText(p)
    local first, last = self:paragraphRange(p)
    return table.concat(self.words, " ", first, last)
end

function Book:chapterOf(i)
    local c = lastAtOrBefore(self.chapters, i, "first")
    return c > 0 and c or nil
end

function Book:endsSentence(i)
    return pacing.endsSentence(self.words[i], self.words[i + 1])
end

-- sentenceStartAtOrBefore do Nano.
function Book:sentenceStart(i)
    local n = #self.words
    if n == 0 then return 1 end
    i = math.max(1, math.min(i, n))
    while i > 1 and not self:endsSentence(i - 1) do i = i - 1 end
    return i
end

-- ReadingLoop::skipSentence: primeira palavra da próxima frase.
function Book:nextSentence(i)
    local n = #self.words
    if n == 0 then return 1 end
    i = math.max(1, math.min(i, n))
    while i < n and not self:endsSentence(i) do i = i + 1 end
    return math.min(i + 1, n)
end

-- ReadingLoop::rewindSentence: início da frase atual, ou da anterior se já estiver no início.
function Book:prevSentence(i)
    local n = #self.words
    if n == 0 then return 1 end
    i = math.max(1, math.min(i, n))
    local start = self:sentenceStart(i)
    if start == i and i > 1 then return self:sentenceStart(i - 1) end
    return start
end

return M
