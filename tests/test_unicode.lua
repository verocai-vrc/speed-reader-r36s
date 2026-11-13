local utf8util = require("utf8util")
local unicode = require("unicode")

local function cps(s)
    local out = {}
    for _, cp in utf8util.iter(s) do out[#out + 1] = cp end
    return out
end

return {
    ["len conta codepoints, não bytes"] = function()
        T.eq(utf8util.len("inexplicável"), 12)
        T.eq(utf8util.len(""), 0)
    end,
    ["iter devolve posição de byte e codepoint"] = function()
        local seen = {}
        for pos, cp in utf8util.iter("aé€") do seen[#seen + 1] = pos .. ":" .. cp end
        T.eq(table.concat(seen, ","), "1:97,2:233,4:8364")
    end,
    ["byte inválido vira U+FFFD e avança um byte"] = function()
        local c = cps("a\233b")
        T.eq(#c, 3)
        T.eq(c[2], 0xFFFD)
        T.eq(c[3], 98)
    end,
    ["encode ida e volta"] = function()
        for _, cp in ipairs({ 65, 0xE9, 0x20AC, 0x1F600 }) do
            T.eq(cps(utf8util.encode(cp))[1], cp)
        end
    end,
    ["isValid"] = function()
        T.ok(utf8util.isValid("coração"))
        T.ok(not utf8util.isValid("\233"))
        T.ok(not utf8util.isValid("\192\128")) -- forma longa
    end,
    ["cp1252 decodifica acentos e aspas tipográficas"] = function()
        T.eq(utf8util.fromCp1252("\233\231\227o"), "éção")
        T.eq(utf8util.fromCp1252("\147aspas\148"), "“aspas”")
        T.eq(utf8util.fromCp1252("\128"), "€")
    end,
    ["lastStart aponta o início do último codepoint"] = function()
        T.eq(utf8util.lastStart("pão"), 4)
        T.eq(utf8util.lastStart("fim…"), 4)
        T.eq(utf8util.lastStart("a"), 1)
    end,
    ["classificação de letras, dígitos e caixa"] = function()
        T.ok(unicode.isVowel(0xE1))
        T.ok(unicode.isVowel(string.byte("Y")))
        T.ok(not unicode.isVowel(string.byte("b")))
        T.ok(unicode.isLetter(0xE7))
        T.ok(not unicode.isLetter(0x2D))
        T.ok(unicode.isLetter(0x4E2D)) -- 中 (Lo)
        T.ok(unicode.isDigit(string.byte("7")))
        T.ok(not unicode.isDigit(0xB2)) -- ² é No, não Nd
        T.ok(unicode.isWordCharacter(string.byte("7")))
        T.ok(not unicode.isWordCharacter(0x2019))
        T.ok(unicode.isUppercaseLetter(0xC7))
        T.ok(unicode.isLowercaseLetter(0xE7))
        T.ok(not unicode.isUppercaseLetter(0x1C5)) -- ǅ é Lt
        T.ok(unicode.isLetter(0x1C5))
    end,
    ["toLowercase segue o Nano"] = function()
        T.eq(unicode.toLowercase(0xC9), 0xE9)
        T.eq(unicode.toLowercase(string.byte("Q")), string.byte("q"))
        T.eq(unicode.toLowercase(0x130), string.byte("i"))
        T.eq(unicode.toLowercase(0x178), 0xFF)
        T.eq(unicode.toLowercase(0x100), 0x101)
        T.eq(unicode.toLowercase(0x139), 0x13A)
        T.eq(unicode.toLowercase(0xD7), 0xD7) -- × não muda
    end,
    ["planos suplementares e scripts CJK"] = function()
        T.ok(unicode.isUppercaseLetter(0x1D400)) -- 𝐀 matemático (Lu)
        T.ok(unicode.isLowercaseLetter(0x10428)) -- caso do teste do Nano
        T.ok(unicode.isDigit(0x0966))
        T.ok(unicode.isCjkText("吾輩"))
        T.ok(unicode.isCjkText("る。"))
        T.ok(not unicode.isCjkText("abc吾"))
        T.ok(not unicode.isCjkText("。"))
    end,
    ["espaço em branco"] = function()
        T.ok(unicode.isWhitespace(0xA0))
        T.ok(unicode.isWhitespace(0x2003))
        T.ok(unicode.isWhitespace(10))
        T.ok(not unicode.isWhitespace(0x200B)) -- zero-width é Cf
    end,
}
