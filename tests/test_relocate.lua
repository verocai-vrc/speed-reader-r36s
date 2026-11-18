local relocate = require("relocate")
local bookbuilder = require("bookbuilder")

local function words(s)
    local t = {}
    for w in s:gmatch("%S+") do t[#t + 1] = w end
    return t
end

local function bookOf(s)
    local b = bookbuilder.new()
    b:paragraph(s)
    return b:build({ title = "T" })
end

local function indexOf(list, w)
    for i, x in ipairs(list) do if x == w then return i end end
end

return {
    ["acha o trecho depois de a legenda e a nota saírem"] = function()
        local old = words("Antes vem isto. O imperador Guangxu. Ele governou o império humana”.1 Assim como seus contemporâneos foram")
        local new = bookOf("Antes vem isto. Ele governou o império humana”. Assim como seus contemporâneos foram")
        local at = indexOf(old, "governou")
        T.eq(new.words[relocate.index(old, at, #old, new)], "governou")
    end,
    ["sem cache antigo: posição proporcional no início da frase"] = function()
        local new = bookOf("Um dois três. Quatro cinco seis. Sete oito nove.")
        T.eq(relocate.index(nil, 10, 18, new), 4) -- palpite 5 ("cinco") recua para "Quatro"
    end,
}
