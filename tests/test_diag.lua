-- Diagnóstico: o texto com bateria, relógio, suspensão, gancho e dicionários, e o teste do despertador do RTC.
package.path = "app/ui/?.lua;" .. package.path
local diag = require("diag")
local fsutil = require("fsutil")
local battery = require("battery")
local power = require("power")

local function tmpDir()
    local p = os.tmpname()
    os.remove(p)
    assert(fsutil.mkdirp(p))
    return p
end

local function write(path, text) assert(fsutil.writeAtomic(path, text)) end

local function fakeRun(results)
    local log = {}
    local run = function(cmd)
        log[#log + 1] = cmd
        for part, r in pairs(results or {}) do
            if cmd:find(part, 1, true) then return r end
        end
        return true
    end
    return run, log
end

-- Console falso: bateria em sysfs, RTC com data e hora, .TIMEOUT de 5 min, /etc/localtime apontando para Manaus.
local function fakeConsole(run)
    local d = tmpDir()
    fsutil.mkdirp(d .. "/ps/battery")
    write(d .. "/ps/battery/capacity", "62\n")
    write(d .. "/ps/battery/status", "Discharging\n")
    write(d .. "/ps/battery/voltage_now", "3780000\n")
    fsutil.mkdirp(d .. "/rtc0")
    write(d .. "/rtc0/wakealarm", "\n")
    write(d .. "/rtc0/date", "2026-11-29\n")
    write(d .. "/rtc0/time", "23:59:01\n")
    write(d .. "/TIMEOUT", "5\n")
    assert(os.execute("ln -s /usr/share/zoneinfo/America/Manaus '" .. d .. "/localtime'"))
    fsutil.mkdirp(d .. "/dic")
    write(d .. "/dic/pt.dat", string.rep("x", 3 * 1048576))
    local cfg = { sleepAfter = "sistema", poweroffAfterH = 12, bootMode = "livro" }
    local p = power.new({ run = run, cfg = cfg, timeoutFile = d .. "/TIMEOUT", rtc = d .. "/rtc0" })
    local ctx = {
        cfg = cfg, now = function() return 0 end, theme = function() return {} end, run = run,
        battery = battery.new({ root = d .. "/ps" }), power = p,
        boothook = { status = function() return "ligado" end },
        dictionaries = { get = function(lang)
            if lang == "pt" then return { datSize = 3 * 1048576, idxSize = 1048576, foldSize = 0, lastMs = 0.42 } end
        end },
        clock = { localtime = d .. "/localtime" },
    }
    return ctx, d
end

return {
    ["diagnóstico: linhas com bateria, hora, fuso e RTC"] = function()
        local run = fakeRun({ ["is-active"] = false })
        local ctx, d = fakeConsole(run)
        local now = 1796000000
        local lines = diag.lines(ctx, { now = now }) -- a pasta do RTC vem do power
        local text = table.concat(lines, "\n")
        T.eq(lines[1], "Bateria: 62% · Discharging · 3,78 V")
        T.eq(lines[2], "Estimativa: ainda medindo")
        T.ok(text:find("\nHora local: " .. os.date("%d/%m/%Y %H:%M", now) .. "\n", 1, true), text)
        T.ok(text:find("\nUTC: " .. os.date("!%d/%m/%Y %H:%M", now) .. "\n", 1, true), text)
        T.ok(text:find("\nFuso: America/Manaus\n", 1, true), text)
        T.ok(text:find("\nRTC: 29/11/2026 23:59:01\n", 1, true), text)
        T.ok(text:find("\nSuspensão do sistema: 5 min, parada pelo leitor\n", 1, true), text)
        T.ok(text:find("\nDescanso do leitor: igual ao sistema (5 min)\n", 1, true), text)
        T.ok(text:find("\nLigar no leitor: último livro, gancho presente\n", 1, true), text)
        T.ok(text:find("\nDicionários: pt (4 MB, última busca 0,4 ms), en não instalado", 1, true), text)
        -- sem RTC e com a suspensão do sistema rodando
        local run2 = fakeRun()
        local ctx2 = fakeConsole(run2)
        ctx2.power = power.new({ run = run2, cfg = ctx2.cfg, rtc = "/nao/existe" })
        text = table.concat(diag.lines(ctx2, { now = now, rtc = "/nao/existe" }), "\n")
        T.ok(text:find("\nRTC: não encontrado\n", 1, true), text)
        T.ok(text:find(", ativa\n", 1, true), text)
        -- carregando: a estimativa não vale
        local ctx3, d3 = fakeConsole(fakeRun())
        write(d3 .. "/ps/battery/status", "Charging\n")
        T.eq(diag.lines(ctx3, { now = now })[2], "Estimativa: carregando")
    end,
    ["diagnóstico: teste do despertador arma +60 s"] = function()
        local run, log = fakeRun()
        local ctx, d = fakeConsole(run)
        local saved = 0
        local Diag = require("diag_screen")
        local s = Diag.new({ wall = function() return 1000 end, rtc = d .. "/rtc0", now = 1796000000 })
        s.ctx = ctx
        s.app = { pop = function() end, saveAll = function() saved = saved + 1 end }
        s:enter()
        T.ok(s:canTest())
        s:button("a")
        local q = fsutil.shellQuote(d .. "/rtc0/wakealarm")
        T.eq(log[#log - 1], "echo 0 | sudo -n tee " .. q)
        T.eq(log[#log], "echo 1060 | sudo -n tee " .. q)
        T.ok(s:busy(0)) -- o aviso fica na tela antes de dormir
        s:update(Diag.SLEEP_DELAY_MS - 1); T.eq(saved, 0)
        s:update(Diag.SLEEP_DELAY_MS)
        T.eq(saved, 1); T.eq(log[#log], "sudo -n systemctl suspend")
        -- o descanso não regrava o despertador por cima do teste no mesmo minuto
        local n = #log
        ctx.power:tick(Diag.SLEEP_DELAY_MS + 100, 1002, {})
        T.eq(#log, n)
    end,
    ["diagnóstico: resultado do teste"] = function()
        local run = fakeRun()
        local ctx, d = fakeConsole(run)
        local Diag = require("diag_screen")
        local function tested(slept)
            local s = Diag.new({ wall = function() return 1000 end, rtc = d .. "/rtc0", now = 1796000000 })
            s.ctx = ctx
            s.app = { pop = function() end, saveAll = function() end }
            s:enter()
            s:button("a"); s:update(Diag.SLEEP_DELAY_MS)
            s:wake({ slept = slept })
            return s.result
        end
        T.eq(tested(61), "Acordou sozinho depois de 61 s")
        T.eq(tested(300.4), "Acordou pelo botão depois de 300 s")
        T.eq(tested(20), "Acordou pelo botão depois de 20 s")
        -- acordar sem teste: nada
        local s = Diag.new({ rtc = d .. "/rtc0", now = 1796000000 })
        s.ctx = ctx; s.app = {}
        s:enter(); s:wake({ slept = 61 }); T.eq(s.result, nil)
        -- sem sudo: não dorme e avisa
        local run2 = fakeRun({ ["systemctl suspend"] = false })
        local ctx2 = fakeConsole(run2)
        local s2 = Diag.new({ wall = function() return 1000 end, rtc = d .. "/rtc0", now = 1796000000 })
        s2.ctx = ctx2; s2.app = { saveAll = function() end }
        s2:enter(); s2:button("a"); s2:update(Diag.SLEEP_DELAY_MS)
        T.eq(s2.result, "Não consegui pôr o console para dormir (sem permissão).")
        T.eq(ctx2.power:activity(10000), false) -- a tela não escureceu: o próximo botão não é engolido
    end,
}
