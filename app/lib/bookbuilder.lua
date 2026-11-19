-- Monta um Book como o IndexedBook::Builder do Nano: palavras pelo tokenizador, parágrafos
-- sem duplicata e capítulo vazio substituído pelo seguinte.
local tokenizer = require("tokenizer")
local unicode = require("unicode")
local book = require("book")
local marks = require("marks")

local M = {}
local Builder = {}
Builder.__index = Builder

function M.new()
    return setmetatable({ words = {}, paraStarts = {}, chapters = {}, marks = {}, pending = true, italic = {},
        noteRefs = {}, emDepth = 0 }, Builder)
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

local function keep(token)
    return token == "-" or token == EM_DASH or hasReadableText(token)
end

-- Posição (início, fim exclusivo) de cada token no texto limpo, na ordem. O tokenizador junta "palavra ..." em
-- "palavra...": sem achar o token inteiro, procura sem as reticências.
local function spans(clean, tokens)
    local list, pos = {}, 1
    for k, t in ipairs(tokens) do
        local s, len = clean:find(t, pos, true), #t
        if not s then
            local base = t:gsub("%.%.%.$", "")
            s, len = clean:find(base, pos, true), #base
        end
        s = s or pos
        list[k] = { s, s + len }
        pos = s + len
    end
    return list
end

-- Palavras de um texto com marcas: a divisão é a do texto sem marcas; depois cada marca vai para a sua palavra.
function Builder:markedText(text)
    local words = self.words
    local clean, list = marks.extract(tokenizer.normalize(text))
    local tokens = tokenizer.splitNormalized(clean)
    local sp = spans(clean, tokens)
    local wordOf, before = {}, #words -- índice da palavra de cada token (nil se o token não vira palavra)
    for k, token in ipairs(tokens) do
        if keep(token) then
            words[#words + 1] = token
            wordOf[k] = #words
        end
    end
    -- itálico: faixas de bytes [a, b) entre abrir e fechar (a contagem continua entre partes do parágrafo)
    local regions, openAt = {}, (self.emDepth > 0) and 1 or nil
    for _, m in ipairs(list) do
        if m.kind == "em+" then
            if self.emDepth == 0 then openAt = m.pos end
            self.emDepth = self.emDepth + 1
        elseif m.kind == "em-" and self.emDepth > 0 then
            self.emDepth = self.emDepth - 1
            if self.emDepth == 0 then regions[#regions + 1] = { openAt, m.pos }; openAt = nil end
        end
    end
    if openAt then regions[#regions + 1] = { openAt, #clean + 2 } end
    for k, span in ipairs(sp) do
        local w = wordOf[k]
        if w then
            for _, r in ipairs(regions) do
                if r[1] < span[2] and r[2] > span[1] then self.italic[w] = true break end
            end
        end
    end
    -- notas: na palavra em que a marca está grudada (dentro ou no fim), senão na anterior, senão na seguinte
    for _, m in ipairs(list) do
        if m.kind == "note" and m.id then
            local at
            for k = #sp, 1, -1 do
                if sp[k][1] < m.pos then
                    for j = k, 1, -1 do if wordOf[j] then at = wordOf[j] break end end
                    break
                end
            end
            -- a palavra anterior só vale se for do mesmo parágrafo
            if not at and before > 0 and before >= (self.paraStarts[#self.paraStarts] or 1) then at = before end
            if not at then
                for k = 1, #sp do if wordOf[k] then at = wordOf[k] break end end
            end
            self.noteRefs[#self.noteRefs + 1] = { at = at or (#words + 1), id = m.id }
        end
    end
end

-- Acrescenta as palavras de `text` ao parágrafo atual (abre um novo se houver um pendente).
function Builder:text(text)
    if self.pending then
        self:addParagraphStart()
        self.pending = false
    end
    if marks.has(text) then return self:markedText(text) end
    local words = self.words
    for _, token in ipairs(tokenizer.split(text)) do
        if keep(token) then
            words[#words + 1] = token
        end
    end
end

function Builder:paragraph(text)
    self.pending = true
    self.emDepth = 0
    self:text(text)
    self.pending = true
end

-- Marca (página ou imagem) antes da próxima palavra: m.at = #words + 1.
function Builder:mark(m)
    m.at = #self.words + 1
    self.marks[#self.marks + 1] = m
end

-- Parágrafo feito de textos e marcas, na ordem.
function Builder:paragraphParts(parts)
    self.pending = true
    self.emDepth = 0
    for _, part in ipairs(parts) do
        if type(part) == "table" then self:mark(part) else self:text(part) end
    end
    self.pending = true
end

-- Remove palavras (índices em ordem crescente) e recua tudo o que aponta para depois delas.
function Builder:dropWords(indices)
    if #indices == 0 then return end
    local removed = {}
    for _, i in ipairs(indices) do removed[i] = true end
    local before = {} -- before[p] = removidas antes da posição p
    local words, count = {}, 0
    for p = 1, #self.words + 1 do
        before[p] = count
        if removed[p] then count = count + 1 elseif p <= #self.words then words[#words + 1] = self.words[p] end
    end
    local function remap(p) return p - (before[p] or count) end
    local italic = {}
    for i in pairs(self.italic) do if not removed[i] then italic[remap(i)] = true end end
    self.italic = italic
    for _, r in ipairs(self.noteRefs) do
        -- nota numa palavra que saiu vai para a palavra anterior
        r.at = removed[r.at] and math.max(1, remap(r.at) - 1) or remap(r.at)
    end
    self.words = words
    for k, s in ipairs(self.paraStarts) do self.paraStarts[k] = remap(s) end
    for _, c in ipairs(self.chapters) do c.first = remap(c.first) end
    for _, m in ipairs(self.marks) do m.at = remap(m.at) end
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
    local pages, images = {}, {}
    for _, m in ipairs(self.marks) do
        if m.mark == "page" then
            if m.at <= n then pages[#pages + 1] = { first = m.at, label = m.label, source = m.source } end
        elseif m.mark == "image" then
            if m.at <= n + 1 then images[#images + 1] = m end
        end
    end
    local italic, idx = {}, {}
    for i in pairs(self.italic) do if i <= n then idx[#idx + 1] = i end end
    table.sort(idx)
    for _, i in ipairs(idx) do
        local last = italic[#italic]
        if last and last.last == i - 1 then last.last = i else italic[#italic + 1] = { first = i, last = i } end
    end
    local noteRefs = {}
    for _, r in ipairs(self.noteRefs) do
        if n > 0 then noteRefs[#noteRefs + 1] = { at = math.max(1, math.min(r.at, n)), id = r.id } end
    end
    return book.wrap({ title = meta.title or "", author = meta.author or "", words = self.words,
        paraStarts = starts, chapters = chapters, pages = pages, images = images, italic = italic,
        noteRefs = noteRefs })
end

return M
