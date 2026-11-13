-- Porte das funções de classificação de rsvpnano/src/text/UnicodeText.h.
-- As categorias gerais vêm de unicode_data.lua (gerado), equivalentes às do HarfBuzz no Nano.
local data = require("unicode_data")
local utf8util = require("utf8util")

local M = {}

local cat, cjk = data.cat, data.cjk
local catCount, cjkCount = #cat / 3, #cjk / 2
local floor = math.floor

local function category(cp)
    local lo, hi = 1, catCount
    while lo <= hi do
        local mid = floor((lo + hi) / 2)
        local base = (mid - 1) * 3
        if cp < cat[base + 1] then hi = mid - 1
        elseif cp > cat[base + 2] then lo = mid + 1
        else return cat[base + 3] end
    end
    return 0
end
M.category = category

function M.isLetter(cp) local c = category(cp); return c >= 1 and c <= 5 end
function M.isDigit(cp) return category(cp) == 6 end
function M.isWordCharacter(cp) local c = category(cp); return c >= 1 and c <= 6 end
function M.isUppercaseLetter(cp) return category(cp) == 1 end
function M.isLowercaseLetter(cp) return category(cp) == 2 end

local function isAsciiWhitespace(cp)
    return cp == 32 or cp == 9 or cp == 10 or cp == 13 or cp == 12 or cp == 11
end
function M.isWhitespace(cp)
    return isAsciiWhitespace(cp) or cp == 0x85 or category(cp) == 7
end

local function even(cp) return cp % 2 == 0 end

function M.toLowercase(cp)
    if cp >= 65 and cp <= 90 then return cp + 32 end
    if (cp >= 0xC0 and cp <= 0xD6) or (cp >= 0xD8 and cp <= 0xDE) then return cp + 0x20 end
    if (cp >= 0x100 and cp <= 0x12E and even(cp)) or (cp >= 0x132 and cp <= 0x136 and even(cp))
        or (cp >= 0x14A and cp <= 0x176 and even(cp)) or (cp >= 0x460 and cp <= 0x480 and even(cp))
        or (cp >= 0x48A and cp <= 0x4BE and even(cp)) or (cp >= 0x4D0 and cp <= 0x4FE and even(cp)) then
        return cp + 1
    end
    if (cp >= 0x139 and cp <= 0x147 and not even(cp)) or (cp >= 0x179 and cp <= 0x17D and not even(cp))
        or (cp >= 0x4C1 and cp <= 0x4CD and not even(cp)) then
        return cp + 1
    end
    if cp >= 0x400 and cp <= 0x40F then return cp + 0x50 end
    if cp >= 0x410 and cp <= 0x42F then return cp + 0x20 end
    if cp == 0x130 then return 105 end
    if cp == 0x178 then return 0xFF end
    if cp == 0x4C0 then return 0x4CF end
    return cp
end

local VOWELS = {}
for _, v in ipairs({
    97, 101, 105, 111, 117, 121,
    0xE0, 0xE1, 0xE2, 0xE3, 0xE4, 0xE5, 0xE6, 0xE8, 0xE9, 0xEA, 0xEB, 0xEC, 0xED, 0xEE, 0xEF,
    0xF2, 0xF3, 0xF4, 0xF5, 0xF6, 0xF8, 0xF9, 0xFA, 0xFB, 0xFC, 0xFD, 0xFF,
    0x101, 0x103, 0x105, 0x113, 0x115, 0x117, 0x119, 0x11B, 0x129, 0x12B, 0x12D, 0x12F, 0x131,
    0x14D, 0x14F, 0x151, 0x153, 0x169, 0x16B, 0x16D, 0x16F, 0x171, 0x173, 0x177,
    0x430, 0x435, 0x438, 0x43E, 0x443, 0x44B, 0x44D, 0x44E, 0x44F, 0x451, 0x454, 0x456, 0x457,
}) do VOWELS[v] = true end

function M.isVowel(cp) return VOWELS[M.toLowercase(cp)] == true end

-- Script Han, Hiragana ou Katakana (UnicodeText::isCjkScript sobre hb_unicode_script).
local function isCjk(cp)
    local lo, hi = 1, cjkCount
    while lo <= hi do
        local mid = floor((lo + hi) / 2)
        local base = (mid - 1) * 2
        if cp < cjk[base + 1] then hi = mid - 1
        elseif cp > cjk[base + 2] then lo = mid + 1
        else return true end
    end
    return false
end
M.isCjk = isCjk

-- UnicodeText::isCjkText: há algum caractere CJK e nenhum outro caractere de palavra.
function M.isCjkText(text)
    local found = false
    for _, cp in utf8util.iter(text) do
        if isCjk(cp) then
            found = true
        elseif M.isWordCharacter(cp) then
            return false
        end
    end
    return found
end

return M
