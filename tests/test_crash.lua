-- Erro de Lua: o console é arrumado (despertador, brilho, progresso) e a tela de erro do LÖVE fecha sozinha.
local crash = require("crash")

local function setup(defaultResult)
    local calls, shown = {}, {}
    local t = 1000
    local frames = {}
    local handler = crash.handler({
        default = function(msg)
            shown[#shown + 1] = msg
            if defaultResult ~= nil then return defaultResult end
            return function() return table.remove(frames, 1) end
        end,
        log = function(m) calls[#calls + 1] = "log:" .. m end,
        clock = function() return t end,
        cleanup = {
            function() calls[#calls + 1] = "alarme" end,
            function() error("brilho quebrado") end,
            function() calls[#calls + 1] = "gravar" end,
        },
    })
    return handler, calls, shown, function(s) t = s end, frames
end

return {
    ["erro: arruma o console e a tela de erro fecha sozinha"] = function()
        local handler, calls, shown, setTime = setup()
        local loop = handler("main.lua:10: boom")
        T.eq(table.concat(calls, ","), "log:erro: main.lua:10: boom,alarme,gravar") -- um passo que falha não para os outros
        T.eq(shown[1], "main.lua:10: boom")
        T.eq(loop(), nil) -- a tela de erro continua
        setTime(1000 + crash.LIMIT_S - 1); T.eq(loop(), nil)
        setTime(1000 + crash.LIMIT_S); T.eq(loop(), 1) -- fecha: o abrir.sh religa a suspensão do ArkOS
    end,
    ["erro: B na tela de erro sai na hora"] = function()
        local handler, _, _, _, frames = setup()
        local loop = handler("x")
        T.eq(loop(), nil)
        frames[1] = 1 -- a tela de erro do LÖVE devolve 1 com B (esc) ou ao fechar
        T.eq(loop(), 1)
    end,
    ["erro sem a tela do LÖVE: sai"] = function()
        local handler, calls = setup(false)
        T.eq(handler("x"), false)
        T.eq(#calls, 3)
        local h2 = crash.handler({ cleanup = {} })
        T.eq(h2("x"), nil)
    end,
}
