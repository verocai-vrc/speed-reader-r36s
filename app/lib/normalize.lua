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

-- Entidades HTML (TextNormalizer.cpp: kEntities, parseNumericEntity, decodeMarkupEntities).
local NAMED = {
    amp = 38, lt = 60, gt = 62, quot = 34, apos = 39, nbsp = 160,
    iexcl = 161, iquest = 191, copy = 169, reg = 174, deg = 176, plusmn = 177,
    sup2 = 178, sup3 = 179, sup1 = 185, frac14 = 188, frac12 = 189, frac34 = 190,
    laquo = 171, raquo = 187, middot = 183, bull = 8226, times = 215, divide = 247,
    ndash = 8211, mdash = 8212, hyphen = 8208, minus = 8722, hellip = 8230, lsquo = 8216,
    rsquo = 8217, sbquo = 8218, ldquo = 8220, rdquo = 8221, bdquo = 8222, lsaquo = 8249,
    rsaquo = 8250, lpar = 40, rpar = 41, lbrack = 91, rbrack = 93, lcub = 123,
    rcub = 125, Agrave = 192, Aacute = 193, Acirc = 194, Atilde = 195, Auml = 196,
    Aring = 197, AElig = 198, Ccedil = 199, Egrave = 200, Eacute = 201, Ecirc = 202,
    Euml = 203, Igrave = 204, Iacute = 205, Icirc = 206, Iuml = 207, ETH = 208,
    Ntilde = 209, Ograve = 210, Oacute = 211, Ocirc = 212, Otilde = 213, Ouml = 214,
    Oslash = 216, Ugrave = 217, Uacute = 218, Ucirc = 219, Uuml = 220, Yacute = 221,
    THORN = 222, szlig = 223, agrave = 224, aacute = 225, acirc = 226, atilde = 227,
    auml = 228, aring = 229, aelig = 230, ccedil = 231, egrave = 232, eacute = 233,
    ecirc = 234, euml = 235, igrave = 236, iacute = 237, icirc = 238, iuml = 239,
    eth = 240, ntilde = 241, ograve = 242, oacute = 243, ocirc = 244, otilde = 245,
    ouml = 246, oslash = 248, ugrave = 249, uacute = 250, ucirc = 251, uuml = 252,
    yacute = 253, thorn = 254, yuml = 255, Dcaron = 270, dcaron = 271, Ecaron = 282,
    ecaron = 283, Ncaron = 327, ncaron = 328, Rcaron = 344, rcaron = 345, Tcaron = 356,
    tcaron = 357, Uring = 366, uring = 367, Odblac = 336, odblac = 337, Udblac = 368,
    udblac = 369, OElig = 338, oelig = 339, Scaron = 352, scaron = 353, Zcaron = 381,
    zcaron = 382, Amacr = 256, amacr = 257, Emacr = 274, emacr = 275, Gcedil = 290,
    Gcommaaccent = 290, gcedil = 291, gcommaaccent = 291, Imacr = 298, imacr = 299, Kcedil = 310,
    Kcommaaccent = 310, kcedil = 311, kcommaaccent = 311, Lcedil = 315, Lcommaaccent = 315, lcedil = 316,
    lcommaaccent = 316, Ncedil = 325, Ncommaaccent = 325, ncedil = 326, ncommaaccent = 326, Edot = 278,
    edot = 279, Iogon = 302, iogon = 303, Uogon = 370, uogon = 371, Umacr = 362,
    umacr = 363, Dstrok = 272, dstrok = 273, ENG = 330, eng = 331, Tstrok = 358,
    tstrok = 359,
}

local function entityCodepoint(name)
    if name:sub(1, 1) == "#" then
        local digits, base = name:sub(2), 10
        if digits:sub(1, 1) == "x" or digits:sub(1, 1) == "X" then digits, base = digits:sub(2), 16 end
        if digits == "" or not digits:match(base == 16 and "^%x+$" or "^%d+$") then return nil end
        local cp = tonumber(digits, base)
        if not cp or cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF) then return nil end
        return cp
    end
    return NAMED[name]
end

-- Texto de uma entidade (sem & e ;), ou nil se desconhecida. Espaços viram " ".
function M.decodeEntity(name)
    local cp = entityCodepoint(name)
    if not cp then return nil end
    if unicode.isWhitespace(cp) then return " " end
    if cp == 0xAD or cp == 0x200B or cp == 0xFEFF or cp < 0x20 or (cp >= 0x7F and cp <= 0x9F) then return "" end
    return utf8util.encode(cp)
end

function M.decodeEntities(text)
    if not text:find("&", 1, true) then return text end
    return (text:gsub("&([^&;]-);", function(name)
        if #name > 31 then return nil end
        return M.decodeEntity(name)
    end))
end

-- Nome do arquivo sem pasta e sem extensão.
function M.baseName(name)
    local base = (name or ""):match("([^/\\]+)$") or ""
    return (base:gsub("%.[^%.]*$", ""))
end

return M
