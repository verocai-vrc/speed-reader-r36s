local battery = require("battery")

-- Pasta sysfs falsa com `battery/capacity`, `status` e `voltage_now`.
local function fakeSys()
    local root = os.tmpname()
    os.remove(root)
    os.execute("mkdir -p '" .. root .. "/battery'")
    return root
end

local function write(path, text)
    local f = assert(io.open(path, "w"))
    f:write(text .. "\n")
    f:close()
end

local function set(root, pct, status, microvolts)
    write(root .. "/battery/capacity", tostring(pct))
    write(root .. "/battery/status", status or "Discharging")
    if microvolts then write(root .. "/battery/voltage_now", tostring(microvolts)) end
end

local MIN = 60000

-- Lê `pct` aos `min` minutos de app acordado.
local function at(b, root, pct, min)
    set(root, pct)
    b:refresh()
    b:update(min * MIN, 1000000 + min * 60)
end

return {
    ["lê porcentagem, status e tensão; relê só depois de 10 s"] = function()
        local root = fakeSys()
        set(root, 62, "Discharging", 3780000)
        local b = battery.new({ root = root })
        b:update(0, 1000)
        T.eq(b:pct(), 62); T.eq(b:status(), "Discharging"); T.eq(b:voltage(), 3.78)
        set(root, 61)
        b:update(5000, 1005)
        T.eq(b:pct(), 62)
        b:update(10000, 1010)
        T.eq(b:pct(), 61)
    end,
    ["sem bateria: tudo nil, sem erro"] = function()
        local b = battery.new({ root = "/nao/existe" })
        T.eq(b:update(0, 0), nil)
        T.eq(b:pct(), nil); T.eq(b:charging(), false); T.eq(b:estimate(), nil)
    end,
    ["acha a pasta da bateria como o ES"] = function()
        local root = os.tmpname()
        os.remove(root)
        os.execute("mkdir -p '" .. root .. "/ac' '" .. root .. "/rk817-battery' '" .. root .. "/usb'")
        T.ok(battery.findRoot(root):find("/rk817%-battery$"), battery.findRoot(root))
        local plain = fakeSys()
        T.ok(battery.findRoot(plain):find("/battery$"))
        T.eq(battery.findRoot("/nao/existe"), nil)
    end,
    ["carregando e cheio"] = function()
        local root = fakeSys()
        set(root, 70, "Charging")
        local b = battery.new({ root = root })
        b:update(0, 0)
        T.eq(b:charging(), true); T.eq(b:full(), false)
        set(root, 100, "Full")
        b:update(10000, 10)
        T.eq(b:charging(), false); T.eq(b:full(), true)
    end,
    ["estimativa só depois de 3 pontos de queda e ignora suspensão"] = function()
        local root = fakeSys()
        local b = battery.new({ root = root })
        at(b, root, 80, 0)
        at(b, root, 79, 12)
        at(b, root, 78, 24)
        T.eq(b:estimate(), nil) -- só 2 pontos
        at(b, root, 77, 36)
        T.ok(math.abs(b:estimate() - 77 / 5) < 0.01, tostring(b:estimate()))
        -- suspenso uma hora entre 79 e 70: a queda da suspensão não entra na taxa
        local r2 = fakeSys()
        local s = battery.new({ root = r2 })
        at(s, r2, 80, 0)
        at(s, r2, 79, 12)
        s:sleptFor(3600)
        at(s, r2, 70, 12.2)
        at(s, r2, 69, 24.2)
        at(s, r2, 68, 36.2)
        T.ok(math.abs(s:estimate() - 68 / 5) < 0.01, tostring(s:estimate()))
    end,
    ["salto do relógio de parede conta como suspensão"] = function()
        local root = fakeSys()
        local b = battery.new({ root = root })
        at(b, root, 80, 0)
        at(b, root, 79, 12)
        set(root, 70)
        b:refresh()
        b:update(12.2 * MIN, 1000000 + 12.2 * 60 + 3600) -- o app ficou parado, o relógio andou uma hora
        at(b, root, 69, 24.2)
        at(b, root, 68, 36.2)
        T.ok(math.abs(b:estimate() - 68 / 5) < 0.01, tostring(b:estimate()))
    end,
    ["salto de vários pontos de uma vez (recalibração) não entra na taxa"] = function()
        local root = fakeSys()
        local b = battery.new({ root = root })
        at(b, root, 80, 0)
        at(b, root, 60, 0.2) -- 20 pontos em 10 s: o medidor recalibrou
        T.eq(b:estimate(), nil)
        at(b, root, 59, 12.2)
        at(b, root, 58, 24.2)
        T.eq(b:estimate(), nil) -- só 2 pontos de verdade
        at(b, root, 57, 36.2)
        T.ok(math.abs(b:estimate() - 57 / 5) < 0.01, tostring(b:estimate()))
    end,
    ["carregando: sem estimativa e sem medir queda"] = function()
        local root = fakeSys()
        local b = battery.new({ root = root })
        for i, pct in ipairs({ 80, 79, 78, 77 }) do at(b, root, pct, (i - 1) * 12) end
        set(root, 77, "Charging")
        b:refresh(); b:update(40 * MIN, 1000000 + 40 * 60)
        T.eq(b:estimate(), nil); T.eq(b:estimateText(), nil)
    end,
    ["formato das horas"] = function()
        T.eq(battery.formatHours(5.2), "~5 h")
        T.eq(battery.formatHours(2), "~2 h")
        T.eq(battery.formatHours(1.5), "~1h30")
        T.eq(battery.formatHours(1.97), "~2 h")
        T.eq(battery.formatHours(1.02), "~1 h")
        T.eq(battery.formatHours(0.66), "~40 min")
        T.eq(battery.formatHours(0.05), "~10 min")
    end,
    ["taxa gravada vale na próxima sessão"] = function()
        local root = fakeSys()
        local file = os.tmpname()
        os.remove(file)
        local b = battery.new({ root = root, file = file })
        for i, pct in ipairs({ 80, 79, 78, 77 }) do at(b, root, pct, (i - 1) * 12) end
        b:save()
        local again = battery.new({ root = root, file = file })
        again:update(0, 0)
        T.ok(again:estimate(), "sem estimativa na sessão seguinte")
        T.eq(again:estimateText(), "~15 h")
        os.remove(file)
    end,
    ["avisos de 10% e 5% uma vez cada, de novo depois de carregar"] = function()
        local root = fakeSys()
        local b = battery.new({ root = root })
        local t = 0
        local function read(pct, status)
            set(root, pct, status)
            t = t + 10000
            return b:update(t, t / 1000)
        end
        T.eq(read(50), nil)
        T.eq(read(10), "Bateria em 10%")
        T.eq(read(9), nil)
        T.eq(read(5), "Bateria em 5% — o progresso está salvo")
        T.eq(read(4), nil)
        T.eq(read(4, "Charging"), nil)
        T.eq(read(9), "Bateria em 10%")
    end,
    ["aviso de 10% com estimativa diz quanto falta de leitura"] = function()
        local root = fakeSys()
        local b = battery.new({ root = root })
        for i, pct in ipairs({ 13, 12, 11 }) do at(b, root, pct, (i - 1) * 12) end
        set(root, 10)
        b:refresh()
        T.eq(b:update(36 * MIN, 1000000 + 36 * 60), "Bateria em 10% · ~2 h de leitura")
    end,
    ["status lido à parte, para o descanso fora da leitura"] = function()
        local root = fakeSys()
        set(root, 50, "Charging")
        local b = battery.new({ root = root })
        T.eq(b:charging(), false) -- ainda não leu nada
        T.eq(b:readStatus(), "Charging"); T.eq(b:charging(), true); T.eq(b:pct(), nil)
        set(root, 50, "Full")
        b:readStatus(); T.eq(b:full(), true)
        T.eq(battery.new({ root = "/nao/existe" }):readStatus(), nil)
    end,
    ["leitura avulsa (diagnóstico) não aprende nem gasta o aviso"] = function()
        local root = fakeSys()
        set(root, 9, "Discharging", 3612000)
        local b = battery.new({ root = root })
        b:read()
        T.eq(b:pct(), 9); T.eq(b:status(), "Discharging"); T.eq(b:voltage(), 3.612)
        T.eq(b:estimate(), nil)
        T.eq(b:update(0, 1000000), "Bateria em 10%")
    end,
}
