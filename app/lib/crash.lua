-- Erro de Lua. A tela de erro do LÖVE espera um B para sempre, e com a suspensão do ArkOS parada pelo abrir.sh ela
-- ficaria acesa até a bateria acabar. Aqui o erro vai para o log, o console é arrumado (cada passo em pcall: o estado
-- pode estar quebrado) e a tela de erro fecha sozinha depois de LIMIT_S, para o abrir.sh religar a suspensão.
local M = {}
M.LIMIT_S = 60

-- opts: default (o errorhandler do LÖVE), cleanup ({ funções }), log(msg), clock() → segundos.
function M.handler(opts)
    return function(msg)
        if opts.log then pcall(opts.log, "erro: " .. tostring(msg)) end
        for _, step in ipairs(opts.cleanup or {}) do pcall(step) end
        if not opts.default then return nil end
        local loop = opts.default(msg)
        if type(loop) ~= "function" then return loop end
        local clock = opts.clock or os.time
        local deadline = clock() + M.LIMIT_S
        return function()
            local r = loop()
            if r ~= nil then return r end
            if clock() >= deadline then return 1 end
        end
    end
end

return M
