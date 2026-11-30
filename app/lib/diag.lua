-- Diagnóstico: o que o leitor sabe do console, em texto (a tela Diagnóstico e o log.txt ao abrir o app).
local clock = require("clock")
local fsutil = require("fsutil")

local M = {}
M.RTC = "/sys/class/rtc/rtc0"
M.BOOT = { es = "não (EmulationStation)", livro = "último livro", biblioteca = "biblioteca" }
M.HOOK = { ligado = "gancho presente", desligado = "gancho ausente", ["sem-ponto"] = "sem ponto no script do ES" }

local function decimal(x, places)
    return (string.format("%." .. places .. "f", x):gsub("%.", ","))
end

local function readLine(path)
    local data = fsutil.readAll(path)
    return data and data:match("^%s*(.-)%s*$") or nil
end

local function batteryLines(b)
    if not b then return { "Bateria: não encontrada" } end
    b:read()
    local parts = {}
    if b:pct() then parts[#parts + 1] = b:pct() .. "%" end
    if b:status() then parts[#parts + 1] = b:status() end
    if b:voltage() then parts[#parts + 1] = decimal(b:voltage(), 2) .. " V" end
    local out = { "Bateria: " .. (#parts > 0 and table.concat(parts, " · ") or "sem leitura") }
    local est = b:estimateText()
    local rate = (b.drops or 0) >= 3 and b.rate
    if b:charging() or b:full() then
        out[#out + 1] = "Estimativa: carregando" .. (rate and (" · " .. decimal(rate, 1) .. "%/h lendo") or "")
    elseif est then
        out[#out + 1] = "Estimativa: " .. est .. (rate and (" · " .. decimal(rate, 1) .. "%/h") or "")
    else
        out[#out + 1] = "Estimativa: ainda medindo"
    end
    return out
end

-- "29/11/2026 23:59:01" a partir de rtc0/date ("2026-11-29") e rtc0/time, ou nil.
local function rtcTime(dir)
    local d, t = readLine(dir .. "/date"), readLine(dir .. "/time")
    local y, mo, da = (d or ""):match("^(%d+)-(%d+)-(%d+)$")
    if not y or not t then return nil end
    return da .. "/" .. mo .. "/" .. y .. " " .. t
end

local function dictionaryLine(ctx)
    local get = ctx.dictionaries and ctx.dictionaries.get
    local parts = {}
    for _, lang in ipairs({ "pt", "en" }) do
        local d = get and get(lang)
        if d then
            local mb = math.floor(((d.datSize or 0) + (d.idxSize or 0) + (d.foldSize or 0)) / 1048576 + 0.5)
            local last = d.lastMs and (", última busca " .. decimal(d.lastMs, 1) .. " ms") or ""
            parts[#parts + 1] = lang .. " (" .. mb .. " MB" .. last .. ")"
        else
            parts[#parts + 1] = lang .. " não instalado"
        end
    end
    return "Dicionários: " .. table.concat(parts, ", ")
end

-- opts (testes): now (epoch), rtc (pasta do RTC).
function M.lines(ctx, opts)
    opts = opts or {}
    local now = opts.now or os.time()
    local out = batteryLines(ctx.battery)
    out[#out + 1] = "Hora local: " .. os.date("%d/%m/%Y %H:%M", now)
    out[#out + 1] = "UTC: " .. os.date("!%d/%m/%Y %H:%M", now)
    out[#out + 1] = "Fuso: " .. (clock.currentZone(ctx.clock and ctx.clock.localtime) or "desconhecido")
    local rtc = opts.rtc or (ctx.power and ctx.power.rtc) or M.RTC
    out[#out + 1] = "RTC: " .. (rtcTime(rtc) or "não encontrado")
    local p, run = ctx.power, ctx.run
    if p then
        local active = run and run("systemctl is-active --quiet autosuspend")
        out[#out + 1] = "Suspensão do sistema: " .. p:systemMinutes() .. " min, "
            .. (active and "ativa" or "parada pelo leitor")
        local v = ctx.cfg and ctx.cfg.sleepAfter
        local rest = v == "nunca" and "nunca"
            or (tonumber(v) and (v .. " min"))
            or ("igual ao sistema (" .. p:systemMinutes() .. " min)")
        out[#out + 1] = "Descanso do leitor: " .. rest
        local h = p:poweroffHours()
        out[#out + 1] = "Desligar dormindo: " .. (h and ("depois de " .. h .. " h") or "não")
    end
    if ctx.boothook then
        local mode = ctx.cfg and ctx.cfg.bootMode or "es"
        local ok, status = pcall(ctx.boothook.status)
        out[#out + 1] = "Ligar no leitor: " .. (M.BOOT[mode] or mode) .. ", " .. (ok and M.HOOK[status] or "?")
    end
    out[#out + 1] = dictionaryLine(ctx)
    return out
end

return M
