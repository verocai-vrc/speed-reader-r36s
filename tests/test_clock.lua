-- Data, hora e fuso do sistema: o epoch em cada fuso e os comandos que acertam o relógio.
local clock = require("clock")
local fsutil = require("fsutil")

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

local function tmpDir()
    local p = os.tmpname()
    os.remove(p)
    assert(fsutil.mkdirp(p))
    return p
end

-- Pasta zoneinfo falsa só com `zones`.
local function zoneinfo(zones)
    local dir = tmpDir()
    for _, z in ipairs(zones) do
        assert(fsutil.mkdirp(dir .. "/" .. z:match("^(.*)/") ))
        assert(fsutil.writeAtomic(dir .. "/" .. z, "TZif"))
    end
    return dir
end

local function opts(zi, extra)
    local used = {}
    local o = { zoneinfo = zi, localtime = "/etc/localtime", rtcDev = "/nao/existe/rtc0",
        useZone = function(z) used[#used + 1] = z end }
    for k, v in pairs(extra or {}) do o[k] = v end
    return o, used
end

local EPOCH = 1796000000

return {
    ["relógio: epoch por fuso"] = function()
        T.eq(clock.epochFor({ 2026, 11, 30, 0, 0 }, "Etc/UTC"), 1795996800)
        T.eq(clock.epochFor({ 2026, 11, 29, 21, 0 }, "America/Sao_Paulo"), clock.epochFor({ 2026, 11, 30, 0, 0 }, "Etc/UTC"))
        T.eq(clock.epochFor({ 2026, 2, 30, 0, 0 }, "Etc/UTC"), nil) -- 30 de fevereiro
        T.eq(clock.epochFor({ 2026, 11, 30, 0, 0 }, "Etc/UTC; rm -rf x"), nil)
    end,
    ["relógio: comandos na ordem"] = function()
        local zi = zoneinfo({ "America/Sao_Paulo", "Etc/UTC" })
        local rtc = tmpDir() .. "/rtc0"
        assert(fsutil.writeAtomic(rtc, ""))
        local run, log = fakeRun()
        local o, used = opts(zi, { rtcDev = rtc })
        local ok, msg = clock.apply({ epoch = EPOCH, zone = "America/Sao_Paulo", oldZone = "Etc/UTC" }, run, o)
        T.ok(ok); T.eq(msg, "Hora ajustada. O EmulationStation usa o fuso novo depois de reiniciar.")
        T.eq(log[1], "sudo -n ln -sf " .. fsutil.shellQuote(zi .. "/America/Sao_Paulo") .. " /etc/localtime")
        T.eq(log[2], "sudo -n date -s @" .. EPOCH)
        T.eq(log[3], "sudo -n hwclock -w")
        T.eq(#log, 3); T.eq(used[1], "America/Sao_Paulo")
        -- mesmo fuso e sem RTC: só a hora
        run, log = fakeRun()
        o, used = opts(zi)
        ok, msg = clock.apply({ epoch = EPOCH, zone = "Etc/UTC", oldZone = "Etc/UTC" }, run, o)
        T.ok(ok); T.eq(msg, "Hora ajustada")
        T.eq(table.concat(log, "|"), "sudo -n date -s @" .. EPOCH); T.eq(#used, 0)
    end,
    ["relógio: fuso inexistente não muda nada"] = function()
        local zi = zoneinfo({ "Etc/UTC" })
        local run, log = fakeRun()
        local o, used = opts(zi)
        local ok, msg = clock.apply({ epoch = EPOCH, zone = "America/Sao_Paulo", oldZone = "Etc/UTC" }, run, o)
        T.eq(ok, false); T.ok(msg:find("Fuso", 1, true), msg)
        T.eq(#log, 0); T.eq(#used, 0)
        ok = clock.apply({ epoch = EPOCH, zone = "../../etc/passwd", oldZone = "Etc/UTC" }, run, o)
        T.eq(ok, false); T.eq(#log, 0)
    end,
    ["relógio: date falhando avisa e para"] = function()
        local zi = zoneinfo({ "America/Sao_Paulo", "Etc/UTC" })
        local rtc = tmpDir() .. "/rtc0"
        assert(fsutil.writeAtomic(rtc, ""))
        local run, log = fakeRun({ ["date -s"] = false })
        local o = opts(zi, { rtcDev = rtc })
        local ok, msg = clock.apply({ epoch = EPOCH, zone = "Etc/UTC", oldZone = "Etc/UTC" }, run, o)
        T.eq(ok, false); T.eq(msg, "Não foi possível ajustar a hora (sem permissão).")
        T.eq(#log, 1) -- nada de hwclock
        -- o fuso falhou: nem a hora
        run, log = fakeRun({ ["ln -sf"] = false })
        local used
        o, used = opts(zi, { rtcDev = rtc })
        ok, msg = clock.apply({ epoch = EPOCH, zone = "America/Sao_Paulo", oldZone = "Etc/UTC" }, run, o)
        T.eq(ok, false); T.eq(msg, "Não foi possível ajustar a hora (sem permissão).")
        T.eq(#log, 1); T.eq(#used, 0)
    end,
    ["relógio: ano antes de 2025 parece errado"] = function()
        T.eq(clock.looksWrong(2019), true)
        T.eq(clock.looksWrong(2024), true)
        T.eq(clock.looksWrong(2025), false)
        T.eq(clock.looksWrong(2026), false)
    end,
    ["relógio: fusos que existem e o atual"] = function()
        local zi = zoneinfo({ "Etc/UTC", "America/Sao_Paulo", "Europe/Lisbon" })
        local list = clock.available(zi)
        T.eq(#list, 3)
        T.eq(list[1][1], "America/Sao_Paulo"); T.eq(list[1][2], "Brasília")
        T.eq(list[2][1], "Europe/Lisbon"); T.eq(list[3][1], "Etc/UTC")
        local dir = tmpDir()
        assert(os.execute("ln -s /usr/share/zoneinfo/America/Manaus '" .. dir .. "/localtime'"))
        T.eq(clock.currentZone(dir .. "/localtime"), "America/Manaus")
        assert(os.execute("ln -s ../usr/share/zoneinfo/Etc/UTC '" .. dir .. "/rel'"))
        T.eq(clock.currentZone(dir .. "/rel"), "Etc/UTC")
        T.eq(clock.currentZone(dir .. "/nao-existe"), nil)
    end,
}
