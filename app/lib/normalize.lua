-- Utilitários de texto do Nano (TextNormalizer.cpp e RsvpDirectives.cpp) usados pelos formatos.
local tokenizer = require("tokenizer")
local unicode = require("unicode")
local utf8util = require("utf8util")

local M = {}

-- normalizeDisplayText: espaços colapsados, NBSP vira espaço, somem hífen suave, ZWSP, BOM e controles.
M.text = tokenizer.normalize

local function trim(s)
    return (s:gsub("^[ \t\n\r\f\v]+", ""):gsub("[ \t\n\r\f\v]+$", ""))
end
M.trim = trim

-- RsvpText::stripBom: apara espaços ASCII e um BOM UTF-8 no início.
function M.stripBom(s)
    s = trim(s)
    if s:sub(1, 3) == "\239\187\191" then s = trim(s:sub(4)) end
    return s
end

-- Minúsculas por codepoint (UnicodeText::toLowercase); serve também para "CAPÍTULO".
function M.lower(s)
    local out = {}
    for _, cp in utf8util.iter(s) do out[#out + 1] = utf8util.encode(unicode.toLowercase(cp)) end
    return table.concat(out)
end

-- RsvpText::prefixHasBoundary, com comparação de caixa que entende acentos.
function M.prefixHasBoundary(text, prefix)
    local n = #prefix
    if #text < n or M.lower(text:sub(1, n)) ~= M.lower(prefix) then return false end
    if #text == n then return true end
    local c = text:sub(n + 1, n + 1)
    return c:find("^[ \t\n\r\f\v:.%-]") ~= nil
end

local MAX_CHAPTER_TITLE = 64
-- Prefixos de título: os do Nano (chapter, part, book) e os portugueses da spec.
local CHAPTER_PREFIXES = { "chapter", "part", "book", "capítulo", "capitulo", "parte", "livro" }

-- RsvpText::chapterTitleFromLine: "# Título" de markdown ou linha que começa com um prefixo.
function M.chapterTitleFromLine(line)
    local trimmed = M.text(M.stripBom(line))
    if trimmed == "" or #trimmed > MAX_CHAPTER_TITLE then return nil end
    if trimmed:sub(1, 1) == "#" then
        local title = trim((trimmed:gsub("^#+", "")))
        return title ~= "" and title or nil
    end
    for _, prefix in ipairs(CHAPTER_PREFIXES) do
        if M.prefixHasBoundary(trimmed, prefix) then return trimmed end
    end
    return nil
end

-- RsvpText::directiveValue: valor depois da diretiva, sem ':' '-' '.' iniciais.
function M.directiveValue(line, directive)
    local value = trim(line:sub(#directive + 1))
    local first = value:sub(1, 1)
    if first == ":" or first == "-" or first == "." then value = trim(value:sub(2)) end
    return M.text(value)
end

-- Nome do arquivo sem pasta e sem extensão.
function M.baseName(name)
    local base = (name or ""):match("([^/\\]+)$") or ""
    return (base:gsub("%.[^%.]*$", ""))
end

return M
