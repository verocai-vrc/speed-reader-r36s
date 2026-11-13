-- UTF-8 para LuaJIT (semântica Lua 5.1): iteração, codificação, validação e CP1252.
local M = {}

local byte, char = string.byte, string.char

-- Decodifica o codepoint que começa em `i`. Devolve (cp, próximo índice).
-- Sequências inválidas viram U+FFFD consumindo um único byte.
local function decodeAt(s, i)
    local c = byte(s, i)
    if c < 0x80 then return c, i + 1 end
    local need, cp, min
    if c >= 0xC2 and c <= 0xDF then need, cp, min = 1, c - 0xC0, 0x80
    elseif c >= 0xE0 and c <= 0xEF then need, cp, min = 2, c - 0xE0, 0x800
    elseif c >= 0xF0 and c <= 0xF4 then need, cp, min = 3, c - 0xF0, 0x10000
    else return 0xFFFD, i + 1 end
    for k = 1, need do
        local b = byte(s, i + k)
        if not b or b < 0x80 or b > 0xBF then return 0xFFFD, i + 1 end
        cp = cp * 64 + (b - 0x80)
    end
    if cp < min or cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF) then return 0xFFFD, i + 1 end
    return cp, i + need + 1
end
M.decodeAt = decodeAt

-- for pos, cp in utf8util.iter(s) do ... end
function M.iter(s)
    local i, n = 1, #s
    return function()
        if i > n then return nil end
        local pos = i
        local cp
        cp, i = decodeAt(s, i)
        return pos, cp
    end
end

function M.len(s)
    local count, i, n = 0, 1, #s
    while i <= n do
        local _
        _, i = decodeAt(s, i)
        count = count + 1
    end
    return count
end

function M.encode(cp)
    if cp < 0x80 then return char(cp) end
    if cp < 0x800 then return char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64) end
    if cp < 0x10000 then
        return char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
    end
    return char(0xF0 + math.floor(cp / 262144), 0x80 + math.floor(cp / 4096) % 64,
        0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end

function M.isValid(s)
    local i, n = 1, #s
    while i <= n do
        local c = byte(s, i)
        local cp, nxt = decodeAt(s, i)
        if cp == 0xFFFD and not (c == 0xEF and byte(s, i + 1) == 0xBF and byte(s, i + 2) == 0xBD) then
            return false
        end
        i = nxt
    end
    return true
end

-- Índice (1-based) do início do último codepoint; 0 para string vazia.
function M.lastStart(s)
    local i = #s
    if i == 0 then return 0 end
    while i > 1 do
        local c = byte(s, i)
        if c < 0x80 or c >= 0xC0 then break end
        i = i - 1
    end
    return i
end

-- Windows-1252 nas posições 0x80–0x9F (as indefinidas viram o próprio byte, como no Latin-1).
local CP1252 = {
    [0x80] = 0x20AC, [0x82] = 0x201A, [0x83] = 0x0192, [0x84] = 0x201E, [0x85] = 0x2026,
    [0x86] = 0x2020, [0x87] = 0x2021, [0x88] = 0x02C6, [0x89] = 0x2030, [0x8A] = 0x0160,
    [0x8B] = 0x2039, [0x8C] = 0x0152, [0x8E] = 0x017D, [0x91] = 0x2018, [0x92] = 0x2019,
    [0x93] = 0x201C, [0x94] = 0x201D, [0x95] = 0x2022, [0x96] = 0x2013, [0x97] = 0x2014,
    [0x98] = 0x02DC, [0x99] = 0x2122, [0x9A] = 0x0161, [0x9B] = 0x203A, [0x9C] = 0x0153,
    [0x9E] = 0x017E, [0x9F] = 0x0178,
}

local cp1252Cache
function M.fromCp1252(s)
    if not cp1252Cache then
        cp1252Cache = {}
        for b = 0, 255 do cp1252Cache[b] = M.encode(CP1252[b] or b) end
    end
    return (s:gsub("[\128-\255]", function(ch) return cp1252Cache[byte(ch)] end))
end

return M
