local powerlog = require("powerlog")

local function tmpdir()
    local d = os.tmpname()
    os.remove(d)
    os.execute("mkdir -p '" .. d .. "/battery' '" .. d .. "/thermal'")
    return d
end

local function write(path, text)
    local f = assert(io.open(path, "w"))
    f:write(text)
    f:close()
end

local function read(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

local function lines(path)
    local out = {}
    for l in (read(path) or ""):gmatch("[^\n]+") do out[#out + 1] = l end
    return out
end

-- Sistema falso: bateria, /proc/meminfo, /proc/uptime e temperatura; relógio fixo em 07/12/2026 21:44:03.
local function fake(opts)
    opts = opts or {}
    local d = tmpdir()
    write(d .. "/battery/capacity", "53\n")
    write(d .. "/battery/status", "Discharging\n")
    write(d .. "/battery/voltage_now", "3621000\n")
    write(d .. "/battery/current_now", "-850000\n")
    write(d .. "/meminfo", "MemTotal:        1013000 kB\nMemFree:          100000 kB\nMemAvailable:     626688 kB\n")
    write(d .. "/uptime", "1234.56 4000.00\n")
    write(d .. "/thermal/temp", "45200\n")
    local log = powerlog.new({
        file = d .. "/energia.txt", root = d, meminfo = d .. "/meminfo", uptime = d .. "/uptime",
        temp = d .. "/thermal/temp", wall = function() return 1796690643 end,
        luaKb = function() return 24678 end, everyMs = opts.everyMs, maxBytes = opts.maxBytes,
        date = function(fmt, t) return os.date("!" .. fmt:gsub("^!", ""), t - 3 * 3600) end,
    })
    return log, d
end

return {
    ["linha com hora, tempo ligado, bateria, corrente, memória, Lua e temperatura"] = function()
        local log, d = fake()
        log:event("início", { reading = false })
        local l = lines(d .. "/energia.txt")
        T.eq(#l, 1)
        T.eq(l[1], "2026-12-07 21:44:03 início up=1235s bat=53% v=3.621 ma=-850 st=Discharging livre=612MB "
            .. "lua=24.1MB temp=45.2C lendo=0")
    end,
    ["sem bateria nem /proc: campos com ?, sem erro"] = function()
        local d = tmpdir()
        local log = powerlog.new({ file = d .. "/energia.txt", root = "/nao/existe", meminfo = "/nao/existe",
            uptime = "/nao/existe", temp = "/nao/existe", wall = function() return 0 end,
            luaKb = function() return 1024 end, date = function() return "D" end })
        log:event("x")
        T.eq(lines(d .. "/energia.txt")[1], "D x up=? bat=? v=? ma=? st=? livre=? lua=1.0MB temp=? lendo=0")
    end,
    ["uma amostra por minuto: a primeira já no primeiro quadro"] = function()
        local log, d = fake()
        log:tick(0, { reading = true })
        log:tick(30000, { reading = true })
        log:tick(59999, { reading = true })
        T.eq(#lines(d .. "/energia.txt"), 1)
        log:tick(60000, { reading = true })
        local l = lines(d .. "/energia.txt")
        T.eq(#l, 2)
        T.ok(l[2]:find(" minuto up=", 1, true), l[2])
        T.ok(l[2]:find("lendo=1$"), l[2])
    end,
    ["um evento não atrasa nem adianta a próxima amostra"] = function()
        local log, d = fake()
        log:tick(0)
        log:event("dormir")
        log:tick(30000)
        T.eq(#lines(d .. "/energia.txt"), 2)
        log:tick(60000)
        T.eq(#lines(d .. "/energia.txt"), 3)
    end,
    ["detalhe do evento entra depois do nome"] = function()
        local log, d = fake()
        log:event("acordou", nil, "dormiu 3600s")
        T.ok(lines(d .. "/energia.txt")[1]:find(" acordou dormiu 3600s up=", 1, true))
    end,
    ["arquivo grande vira energia.txt.1 e recomeça"] = function()
        local log, d = fake({ maxBytes = 300 })
        for k = 1, 3 do log:event("e" .. k) end
        local old = lines(d .. "/energia.txt.1")
        local cur = lines(d .. "/energia.txt")
        T.eq(#old, 2)
        T.eq(#cur, 1)
        T.ok(cur[1]:find(" e3 ", 1, true))
        for k = 4, 6 do log:event("e" .. k) end
        T.ok(lines(d .. "/energia.txt.1")[1]:find(" e3 ", 1, true), "a cópia velha é substituída")
    end,
    ["pasta inexistente: não grava e não dá erro"] = function()
        local log = powerlog.new({ file = "/nao/existe/energia.txt", root = "/nao/existe",
            wall = function() return 0 end, luaKb = function() return 0 end })
        log:event("x")
        log:tick(0)
    end,
}
