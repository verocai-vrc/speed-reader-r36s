-- Porte de rsvpnano/src/text/TextNormalizer.cpp (normalizeDisplayText) e RsvpTokenizer.{h,cpp}.
local utf8util = require("utf8util")
local unicode = require("unicode")

local M = {}

local byte, sub = string.byte, string.sub
local decodeAt, encode = utf8util.decodeAt, utf8util.encode
local EM_DASH = "\226\128\148"

-- Decodifica como Utf8Text::next do Nano: byte inválido vira '?' e avança 1 byte.
local function nextCp(s, i)
    local cp, nxt = decodeAt(s, i)
    if cp == 0xFFFD and nxt == i + 1 then cp = 63 end
    return cp, nxt
end
M.nextCp = nextCp

-- normalizeDisplayText: espaços Unicode viram um espaço só; somem hífen suave, ZWSP, BOM e controles.
function M.normalize(text)
    local out, n = {}, 0
    local lastSpace = true -- evita espaço no início
    local i, len = 1, #text
    while i <= len do
        local c = byte(text, i)
        if c >= 0x21 and c < 0x7F then
            -- ASCII imprimível: caminho rápido
            local j = i
            while j < len do
                local d = byte(text, j + 1)
                if d < 0x21 or d >= 0x7F then break end
                j = j + 1
            end
            n = n + 1
            out[n] = sub(text, i, j)
            lastSpace = false
            i = j + 1
        else
            local cp, nxt = nextCp(text, i)
            if unicode.isWhitespace(cp) then
                if not lastSpace then
                    n = n + 1
                    out[n] = " "
                    lastSpace = true
                end
            elseif not (cp == 0xAD or cp == 0x200B or cp == 0xFEFF or cp < 0x20 or (cp >= 0x7F and cp <= 0x9F)) then
                n = n + 1
                out[n] = (nxt - i > 1 and cp ~= 63) and sub(text, i, nxt - 1) or encode(cp)
                lastSpace = false
            end
            i = nxt
        end
    end
    if n > 0 and out[n] == " " then out[n] = nil end
    return table.concat(out)
end

-- Detail::isInlineWordHyphen: '-' entre dois caracteres de palavra, sem outro '-' colado.
local function isInlineWordHyphen(text, i)
    if i == 1 or i >= #text then return false end
    if byte(text, i - 1) == 45 or byte(text, i + 1) == 45 then return false end
    local before = sub(text, 1, i - 1)
    local prev = nextCp(before, utf8util.lastStart(before))
    local nxt = nextCp(text, i + 1)
    return unicode.isWordCharacter(prev) and unicode.isWordCharacter(nxt)
end

local CJK_PHRASE_END = {
    [44] = true, [59] = true, [58] = true, [33] = true, [63] = true,
    [0x3001] = true, [0x3002] = true, [0xFF01] = true, [0xFF0C] = true, [0xFF1A] = true, [0xFF1B] = true,
    [0xFF1F] = true,
}
local CJK_PHRASE_CHARACTERS = 2

-- appendNormalizedLineWords sobre um texto já normalizado.
function M.splitNormalized(line)
    local words, count = {}, 0
    local pending = nil

    local function emit(token)
        count = count + 1
        words[count] = token
    end
    local function flushPending()
        if pending then
            emit(pending)
            pending = nil
        end
    end
    local function queueToken(token)
        if token == "" then return end
        if token == "..." then
            if pending then pending = pending .. "..." end
            return
        end
        if token == "-" or token == EM_DASH then
            flushPending()
            emit(token)
            return
        end
        flushPending()
        pending = token
    end
    local function finishToken(token)
        if not unicode.isCjkText(token) then
            queueToken(token)
            return
        end
        local phraseStart, characters, breakBefore = 1, 0, false
        local i, len = 1, #token
        while i <= len do
            local cp, nxt = nextCp(token, i)
            if unicode.isWordCharacter(cp) then
                if characters >= CJK_PHRASE_CHARACTERS or breakBefore then
                    queueToken(sub(token, phraseStart, i - 1))
                    phraseStart = i
                    characters = 0
                    breakBefore = false
                end
                characters = characters + 1
            end
            if CJK_PHRASE_END[cp] then breakBefore = true end
            i = nxt
        end
        queueToken(sub(token, phraseStart))
    end

    local current, cn = {}, 0
    local function flushCurrent()
        if cn == 0 then return end
        local token = table.concat(current, "", 1, cn)
        cn = 0
        finishToken(token)
    end

    local i, len = 1, #line
    while i <= len do
        local c = byte(line, i)
        if c <= 32 then
            flushCurrent()
        elseif c == 0xE2 and sub(line, i, i + 2) == EM_DASH then
            flushCurrent()
            finishToken(EM_DASH)
            i = i + 2
        elseif c == 45 then
            if isInlineWordHyphen(line, i) then
                cn = cn + 1
                current[cn] = "-"
            else
                flushCurrent()
                finishToken("-")
                while i + 1 <= len and byte(line, i + 1) == 45 do i = i + 1 end
            end
        elseif c == 46 and i + 2 <= len and byte(line, i + 1) == 46 and byte(line, i + 2) == 46 then
            cn = cn + 1
            current[cn] = "..."
            i = i + 2
            while i + 1 <= len and byte(line, i + 1) == 46 do i = i + 1 end
            flushCurrent()
        else
            -- trecho comum: copia até o próximo byte que tenha regra própria
            local j = i
            while j < len do
                local d = byte(line, j + 1)
                if d <= 32 or d == 45 or d == 46 or d == 0xE2 then break end
                j = j + 1
            end
            cn = cn + 1
            current[cn] = sub(line, i, j)
            i = j
        end
        i = i + 1
    end
    flushCurrent()
    flushPending()
    return words
end

-- RsvpText::appendLineWords: normaliza e separa em palavras.
function M.split(text)
    return M.splitNormalized(M.normalize(text))
end

return M
