-- Monta um Book como o IndexedBook::Builder do Nano: palavras pelo tokenizador, parágrafos
-- sem duplicata e capítulo vazio substituído pelo seguinte.
local tokenizer = require("tokenizer")
local unicode = require("unicode")
local book = require("book")

local M = {}
local Builder = {}
Builder.__index = Builder

function M.new()
    return setmetatable({ words = {}, paraStarts = {}, chapters = {}, pending = true }, Builder)
end

local EM_DASH = "\226\128\148"

-- RsvpText::hasReadableText
local function hasReadableText(token)
    for _, cp in require("utf8util").iter(token) do
        if unicode.isWordCharacter(cp) then return true end
    end
    return false
end

function Builder:newParagraph() self.pending = true end

function Builder:addParagraphStart()
    local at = #self.words + 1
    if self.paraStarts[#self.paraStarts] ~= at then self.paraStarts[#self.paraStarts + 1] = at end
end

-- Acrescenta as palavras de `text` ao parágrafo atual (abre um novo se houver um pendente).
function Builder:text(text)
    if self.pending then
        self:addParagraphStart()
        self.pending = false
    end
    local words = self.words
    for _, token in ipairs(tokenizer.split(text)) do
        if token == "-" or token == EM_DASH or hasReadableText(token) then
            words[#words + 1] = token
        end
    end
end

function Builder:paragraph(text)
    self.pending = true
    self:text(text)
    self.pending = true
end

function Builder:chapter(title)
    if not title or title == "" then return end
    local marker = { title = title, first = #self.words + 1 }
    local last = self.chapters[#self.chapters]
    if last and last.first == marker.first then
        self.chapters[#self.chapters] = marker
    else
        self.chapters[#self.chapters + 1] = marker
    end
    self.pending = true
end

function Builder:build(meta)
    meta = meta or {}
    local n = #self.words
    local starts = {}
    for _, s in ipairs(self.paraStarts) do
        if s <= n and s ~= starts[#starts] then starts[#starts + 1] = s end
    end
    if n > 0 and starts[1] ~= 1 then table.insert(starts, 1, 1) end
    local chapters = {}
    for _, c in ipairs(self.chapters) do
        if c.first <= n then chapters[#chapters + 1] = c end
    end
    return book.wrap({ title = meta.title or "", author = meta.author or "", words = self.words,
        paraStarts = starts, chapters = chapters })
end

return M
