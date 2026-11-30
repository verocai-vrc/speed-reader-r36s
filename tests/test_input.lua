local input = require("input")

-- Nomes dos eventos de apertar ("*" = repetição); `all` inclui os de soltar, marcados com "^".
local function names(events, all)
    local t = {}
    for _, e in ipairs(events) do
        if e.release then
            if all then t[#t + 1] = e.name .. "^" end
        else
            t[#t + 1] = e.name .. (e.rep and "*" or "")
        end
    end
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
        T.eq(names(i:poll(100)), "l1,a")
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
    ["select + start saem sem marcar nada"] = function()
        local i = input.new({ delay = 350, interval = 90 })
        i:gamepadPressed("back", 0)
        i:gamepadPressed("start", 10)
        T.eq(names(i:poll(20)), "quit")
        local j = input.new({ delay = 350, interval = 90 })
        j:gamepadPressed("back", 0)
        j:gamepadReleased("back", 100)
        j:gamepadPressed("start", 400)
        T.eq(names(j:poll(410)), "quit")
        T.eq(names(j:poll(2000)), "")
        local k = input.new({ delay = 350, interval = 90 })
        k:gamepadPressed("back", 0)
        k:gamepadReleased("back", 100)
        k:gamepadPressed("start", 900)
        T.eq(names(k:poll(910)), "select,start")
    end,
    ["toque no select chega 500 ms depois de soltar"] = function()
        local i = input.new()
        i:gamepadPressed("back", 0)
        T.eq(names(i:poll(10)), "")
        i:gamepadReleased("back", 100)
        T.eq(names(i:poll(599), true), "select^")
        T.eq(names(i:poll(600)), "select")
        T.eq(names(i:poll(2000)), "")
    end,
    ["select segurado com cima e baixo vira brilho, sem toque"] = function()
        local i = input.new()
        i:gamepadPressed("back", 0)
        i:gamepadPressed("dpup", 100)
        i:gamepadReleased("dpup", 150)
        i:gamepadPressed("dpdown", 200)
        T.eq(names(i:poll(210)), "select+up,select+down")
        i:gamepadReleased("dpdown", 250)
        i:gamepadReleased("back", 300)
        T.eq(names(i:poll(2000)), "")
    end,
    ["select segurado 600 ms sem combinação: selecthold e, ao soltar, só o soltar"] = function()
        local i = input.new()
        i:gamepadPressed("back", 0)
        T.eq(names(i:poll(599)), "")
        T.eq(names(i:poll(700)), "selecthold")
        T.eq(names(i:poll(800)), "")
        i:gamepadReleased("back", 900)
        T.eq(names(i:poll(2000), true), "select^")
    end,
    ["soltar um botão gera evento de soltar"] = function()
        local i = input.new()
        i:gamepadPressed("a", 0)
        i:gamepadReleased("a", 100)
        T.eq(names(i:poll(110), true), "a,a^")
        i:keyPressed("tab", 200)
        i:keyReleased("tab", 300)
        T.eq(names(i:poll(310), true), "x,x^")
    end,
    ["cliques dos analógicos viram l3 e r3"] = function()
        local i = input.new()
        i:gamepadPressed("leftstick", 0)
        i:gamepadPressed("rightstick", 0)
        i:keyPressed("v", 0)
        i:keyPressed("n", 0)
        T.eq(names(i:poll(10)), "l3,r3")
    end,
    ["analógico direito vira rleft/rright/rup/rdown com repetição"] = function()
        local i = input.new({ delay = 350, interval = 90 })
        i:gamepadAxis("rightx", 0.7, 0)
        T.eq(names(i:poll(0)), "rright")
        T.eq(names(i:poll(529)), "rright*,rright*")
        i:gamepadAxis("rightx", 0.2, 540)
        T.eq(names(i:poll(540), true), "rright^")
        i:gamepadAxis("righty", -0.8, 600)
        i:gamepadAxis("righty", 0, 620)
        i:gamepadAxis("rightx", -0.9, 640)
        i:gamepadAxis("righty", 0.9, 660)
        T.eq(names(i:poll(670)), "rup,rleft,rdown")
        T.ok(i:isHeld("rleft")); T.ok(i:isHeld("rdown"))
    end,
    ["analógico direito não mexe no direcional"] = function()
        local i = input.new()
        i:gamepadAxis("rightx", -1, 0)
        i:gamepadAxis("righty", 1, 0)
        T.eq(i:isHeld("left"), false); T.eq(i:isHeld("down"), false)
        T.eq(names(i:poll(10)), "rleft,rdown")
    end,
    ["R3 logo depois de mexer o analógico direito é ignorado"] = function()
        local i = input.new()
        i:gamepadAxis("rightx", 1, 0)
        i:gamepadAxis("rightx", 0, 50)
        i:poll(60)
        i:gamepadPressed("rightstick", 200)
        i:keyPressed("n", 205) -- o gptokeyb manda a tecla do mesmo clique
        i:gamepadReleased("rightstick", 260)
        i:keyReleased("n", 265)
        T.eq(names(i:poll(270), true), "")
        i:gamepadPressed("rightstick", 400)
        T.eq(names(i:poll(400)), "r3")
    end,
    ["teclado"] = function()
        local i = input.new({ delay = 350, interval = 90 })
        for _, key in ipairs({ "space", "escape", "tab", "c", "return", "pageup", "pagedown", "home", "end", "f1",
            "left", "up" }) do
            i:keyPressed(key, 0)
            i:keyReleased(key, 1)
        end
        T.eq(names(i:poll(2)), "a,b,x,y,start,l1,r1,l2,r2,left,up")
        T.eq(names(i:poll(1000)), "select")
        i:keyPressed("backspace", 3)
        T.eq(names(i:poll(4)), "b")
    end,
    ["saida.gptk manda cada botão para a tecla do mesmo botão lógico"] = function()
        -- O gptokeyb roda junto com o app; se um botão virasse a tecla de outro, um aperto valeria dois.
        local pads = { a = "a", b = "b", x = "x", y = "y", start = "start", back = "back", l1 = "leftshoulder",
            r1 = "rightshoulder", up = "dpup", down = "dpdown", left = "dpleft", right = "dpright", l3 = "leftstick",
            r3 = "rightstick" }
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
            i:gamepadReleased(padButton, now + 20)
            i:keyReleased(gptkNames[key] or key, now + 25)
            local events = i:poll(now + 2000)
            T.eq(names(events), padButton == "back" and "select" or names({ events[1] }), gpButton .. " -> " .. key)
            T.eq(#events, 2, gpButton .. " -> " .. key .. " (apertar e soltar)")
        end
        for _, trig in ipairs({ "l2", "r2" }) do
            T.ok(map[trig], "saida.gptk sem " .. trig)
            local i = input.new()
            i:gamepadAxis(trig == "l2" and "triggerleft" or "triggerright", 1, 1000)
            i:keyPressed(map[trig], 1005)
            T.eq(#i:poll(1010), 1, trig .. " -> " .. map[trig])
        end
        -- Os analógicos: sem linha no arquivo o gptokeyb usa teclas próprias, e o analógico direito na horizontal
        -- virava outro botão (mudava a página em vez de andar com o cursor). Cada direção vai para a tecla da
        -- mesma direção lógica: um movimento vale um evento.
        local sticks = {
            { "left_analog_up", "lefty", -1, "up" }, { "left_analog_down", "lefty", 1, "down" },
            { "left_analog_left", "leftx", -1, "left" }, { "left_analog_right", "leftx", 1, "right" },
            { "right_analog_up", "righty", -1, "rup" }, { "right_analog_down", "righty", 1, "rdown" },
            { "right_analog_left", "rightx", -1, "rleft" }, { "right_analog_right", "rightx", 1, "rright" },
        }
        for _, s in ipairs(sticks) do
            local line, axis, value, logical = s[1], s[2], s[3], s[4]
            local key = map[line]
            T.ok(key, "saida.gptk sem " .. line)
            local i = input.new()
            i:gamepadAxis(axis, value, 1000)
            i:keyPressed(gptkNames[key] or key, 1005)
            i:gamepadAxis(axis, 0, 1020)
            i:keyReleased(gptkNames[key] or key, 1025)
            local events = i:poll(1030)
            T.eq(names(events, true), logical .. "," .. logical .. "^", line .. " -> " .. key .. " (um evento e o soltar)")
        end
    end,
}
