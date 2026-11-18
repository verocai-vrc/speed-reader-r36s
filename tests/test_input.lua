local input = require("input")

local function names(events)
    local t = {}
    for _, e in ipairs(events) do t[#t + 1] = e.name .. (e.rep and "*" or "") end
    return table.concat(t, ",")
end

return {
    ["isHeld: segurado pelo direcional ou pelo analógico até soltar todos"] = function()
        local inp = input.new()
        T.eq(inp:isHeld("left"), false)
        inp:gamepadPressed("dpleft", 0)
        inp:gamepadAxis("leftx", -1, 10)
        inp:gamepadReleased("dpleft")
        T.eq(inp:isHeld("left"), true)
        inp:gamepadAxis("leftx", 0, 20)
        T.eq(inp:isHeld("left"), false)
    end,
    ["botão do gamepad vira nome lógico"] = function()
        local i = input.new({ delay = 350, interval = 90 })
        i:gamepadPressed("dpup", 0)
        i:gamepadReleased("dpup", 50)
        T.eq(names(i:poll(60)), "up")
        i:gamepadPressed("leftshoulder", 100)
        i:gamepadPressed("back", 100)
        i:gamepadPressed("a", 100)
        T.eq(names(i:poll(100)), "l1,select,a")
    end,
    ["repetição ao segurar direcional"] = function()
        local i = input.new({ delay = 350, interval = 90 })
        i:gamepadPressed("dpleft", 0)
        T.eq(names(i:poll(0)), "left")
        T.eq(names(i:poll(349)), "")
        T.eq(names(i:poll(529)), "left*,left*")
        T.eq(names(i:poll(530)), "left*")
        i:gamepadReleased("dpleft", 540)
        T.eq(names(i:poll(1000)), "")
    end,
    ["botões de ação não repetem"] = function()
        local i = input.new({ delay = 350, interval = 90 })
        i:gamepadPressed("a", 0)
        T.eq(names(i:poll(2000)), "a")
    end,
    ["gatilho como eixo com histerese"] = function()
        local i = input.new({ delay = 350, interval = 90 })
        i:gamepadAxis("triggerleft", 0.7, 0)
        i:gamepadAxis("triggerleft", 0.65, 10)
        i:gamepadAxis("triggerleft", 0.2, 20)
        i:gamepadAxis("triggerleft", 0.8, 30)
        T.eq(names(i:poll(40)), "l2,l2")
    end,
    ["analógico vira direcional sem duplicar com o d-pad"] = function()
        local i = input.new({ delay = 350, interval = 90 })
        i:gamepadAxis("lefty", -0.9, 0)
        i:gamepadPressed("dpup", 5)
        i:gamepadAxis("lefty", -0.4, 10)
        i:gamepadAxis("lefty", 0.1, 20)
        T.eq(names(i:poll(30)), "up")
        i:gamepadReleased("dpup", 40)
        i:gamepadAxis("leftx", 0.95, 50)
        T.eq(names(i:poll(60)), "right")
    end,
    ["select + start saem"] = function()
        local i = input.new({ delay = 350, interval = 90 })
        i:gamepadPressed("back", 0)
        i:gamepadPressed("start", 10)
        T.eq(names(i:poll(20)), "select,quit")
        local j = input.new({ delay = 350, interval = 90 })
        j:gamepadPressed("back", 0)
        j:gamepadReleased("back", 100)
        j:gamepadPressed("start", 400)
        T.eq(names(j:poll(410)), "select,quit")
        local k = input.new({ delay = 350, interval = 90 })
        k:gamepadPressed("back", 0)
        k:gamepadReleased("back", 100)
        k:gamepadPressed("start", 900)
        T.eq(names(k:poll(910)), "select,start")
    end,
    ["teclado"] = function()
        local i = input.new({ delay = 350, interval = 90 })
        for _, key in ipairs({ "space", "escape", "tab", "c", "return", "pageup", "pagedown", "home", "end", "f1",
            "left", "up" }) do
            i:keyPressed(key, 0)
            i:keyReleased(key, 1)
        end
        T.eq(names(i:poll(2)), "a,b,x,y,start,l1,r1,l2,r2,select,left,up")
        i:keyPressed("backspace", 3)
        T.eq(names(i:poll(4)), "b")
    end,
    ["saida.gptk manda cada botão para a tecla do mesmo botão lógico"] = function()
        -- O gptokeyb roda junto com o app; se um botão virasse a tecla de outro, um aperto valeria dois.
        local pads = { a = "a", b = "b", x = "x", y = "y", start = "start", back = "select", l1 = "leftshoulder",
            r1 = "rightshoulder", up = "dpup", down = "dpdown", left = "dpleft", right = "dpright" }
        local gptkNames = { esc = "escape", enter = "return" }
        local f = assert(io.open("app/saida.gptk"))
        local map = {}
        for line in f:lines() do
            local k, v = line:match("^%s*([%w_]+)%s*=%s*([%w_]+)%s*$")
            if k then map[k] = v end
        end
        f:close()
        for gpButton, padButton in pairs(pads) do
            local key = map[gpButton]
            T.ok(key, "saida.gptk sem " .. gpButton)
            local now = 1000
            local i = input.new()
            i:gamepadPressed(padButton, now)
            i:keyPressed(gptkNames[key] or key, now + 5)
            local events = i:poll(now + 10)
            T.eq(#events, 1, gpButton .. " -> " .. key)
        end
        for _, trig in ipairs({ "l2", "r2" }) do
            T.ok(map[trig], "saida.gptk sem " .. trig)
            local i = input.new()
            i:gamepadAxis(trig == "l2" and "triggerleft" or "triggerright", 1, 1000)
            i:keyPressed(map[trig], 1005)
            T.eq(#i:poll(1010), 1, trig .. " -> " .. map[trig])
        end
    end,
}
