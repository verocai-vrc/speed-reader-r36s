local pacing = require("pacing")
local tokenizer = require("tokenizer")

local function cfg(wpm, long, complex, punct)
    return { wpm = wpm, longWordDelayMs = long, complexWordDelayMs = complex, punctuationDelayMs = punct }
end
local D = cfg(300, 200, 200, 200)

return {
    ["intervalo base"] = function()
        T.eq(pacing.wordDurationMs("a", "b", D), 200)
        T.eq(pacing.wordDurationMs("a", "b", cfg(600, 200, 200, 200)), 100)
        T.eq(pacing.DEFAULTS.wpm, 300)
        T.eq(pacing.DEFAULTS.punctuationDelayMs, 200)
    end,
    ["adjustWpm segue os passos do Nano"] = function()
        T.eq(pacing.adjustWpm(300, 1), 325)
        T.eq(pacing.adjustWpm(100, 1), 125)
        T.eq(pacing.adjustWpm(95, 1), 100)
        T.eq(pacing.adjustWpm(90, 1), 100)
        T.eq(pacing.adjustWpm(100, -1), 90)
        T.eq(pacing.adjustWpm(105, -1), 100)
        T.eq(pacing.adjustWpm(10, -1), 10)
        T.eq(pacing.adjustWpm(1000, 1), 1000)
    end,
    ["abreviação não pausa como fim de frase"] = function()
        T.eq(pacing.wordDurationMs("Sr.", "Silva", D), 200)
        T.ok(pacing.wordDurationMs("fim.", "Outra", D) > 400)
        T.ok(not pacing.endsSentence("Dr.", "Costa"))
        T.ok(pacing.endsSentence("chuva.", nil))
        T.ok(pacing.endsSentence("aí?\"", "Nada."))
    end,
    ["começa com minúscula"] = function()
        T.ok(pacing.startsWithLowercase("«olá"))
        T.ok(not pacing.startsWithLowercase("Olá"))
        T.ok(not pacing.startsWithLowercase("123"))
    end,
    ["foco do ORP (byte 1-based)"] = function()
        T.eq(pacing.focusOffset("inexplicável"), 4)
        T.eq(pacing.focusOffset("a"), 1)
        T.eq(pacing.focusOffset(""), nil)
        T.eq(pacing.focusOffset("“Olá"), 5)
        T.eq(pacing.focusOffset("—"), 1)
    end,
    ["clampDelay"] = function()
        T.eq(pacing.clampDelay(-5), 0)
        T.eq(pacing.clampDelay(620), 600)
        T.eq(pacing.clampDelay(260), 250)
        T.eq(pacing.clampDelay(280), 300)
    end,
    ["tokenizador junta reticências e separa travessões"] = function()
        local w = tokenizer.split("Não sei ... - disse — ele, guarda-chuva --  fim")
        T.eq(table.concat(w, "|"), "Não|sei...|-|disse|—|ele,|guarda-chuva|-|fim")
        T.eq(#tokenizer.split("   "), 0)
        T.eq(table.concat(tokenizer.split("a\194\173b\226\128\139c"), "|"), "abc") -- soft hyphen e ZWSP somem
    end,
}
