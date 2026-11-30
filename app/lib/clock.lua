-- Data, hora e fuso do sistema: os fusos oferecidos, o epoch de uma data num fuso e os comandos que acertam o relógio
-- (o mesmo /etc/localtime que o EmulationStation usa, a hora do sistema e o RTC).
local fsutil = require("fsutil")

local M = {}
M.ZONEINFO = "/usr/share/zoneinfo"
M.LOCALTIME = "/etc/localtime"
M.RTC_DEV = "/dev/rtc0"
M.ZONES = {
    { "America/Sao_Paulo", "Brasília" }, { "America/Noronha", "Fernando de Noronha" },
    { "America/Manaus", "Manaus" }, { "America/Rio_Branco", "Rio Branco" }, { "Europe/Lisbon", "Lisboa" },
    { "America/New_York", "Nova York" }, { "Europe/London", "Londres" }, { "Etc/UTC", "UTC" },
}
M.FAILED = "Não foi possível ajustar a hora (sem permissão)."

-- Nome de fuso seguro para comandos e caminhos ("America/Sao_Paulo"; nada de "..", espaço ou ";").
local function validZone(zone)
    return type(zone) == "string" and zone:match("^[%w_%+%-]+[%w_%+%-/]*$") ~= nil and not zone:find("..", 1, true)
end

-- Os fusos da lista que existem em `zoneinfo`, na ordem da lista.
function M.available(zoneinfo)
    local out = {}
    for _, z in ipairs(M.ZONES) do
        if fsutil.exists((zoneinfo or M.ZONEINFO) .. "/" .. z[1]) then out[#out + 1] = z end
    end
    return out
end

-- O fuso para onde /etc/localtime aponta ("America/Sao_Paulo"), ou nil.
function M.currentZone(localtime)
    local p = io.popen("readlink " .. fsutil.shellQuote(localtime or M.LOCALTIME) .. " 2>/dev/null")
    if not p then return nil end
    local target = p:read("*l")
    p:close()
    local zone = target and target:match("zoneinfo/(.+)$")
    return validZone(zone) and zone or nil
end

-- Epoch de { ano, mês, dia, hora, minuto } no fuso `zone`, ou nil (data que não existe, fuso inválido).
function M.epochFor(fields, zone)
    if not validZone(zone) then return nil end
    local y, mo, d, h, mi = tonumber(fields[1]), tonumber(fields[2]), tonumber(fields[3]), tonumber(fields[4]),
        tonumber(fields[5])
    if not (y and mo and d and h and mi) then return nil end
    local when = string.format("%04d-%02d-%02d %02d:%02d:00", y, mo, d, h, mi)
    local p = io.popen("TZ=" .. zone .. " date -d " .. fsutil.shellQuote(when) .. " +%s 2>/dev/null")
    if not p then return nil end
    local out = p:read("*l")
    p:close()
    return tonumber(out)
end

-- O próprio processo passa a usar o fuso novo já (a glibc guarda o fuso que leu de /etc/localtime).
function M.useZone(zone, zoneinfo)
    return pcall(function()
        local ffi = require("ffi")
        pcall(ffi.cdef, "int setenv(const char *name, const char *value, int overwrite); void tzset(void);")
        ffi.C.setenv("TZ", ":" .. (zoneinfo or M.ZONEINFO) .. "/" .. zone, 1)
        ffi.C.tzset()
    end)
end

-- Acerta fuso (se mudou), hora e RTC, nessa ordem; para no primeiro comando que falhar.
-- req = { epoch, zone, oldZone }; opts = { zoneinfo, localtime, rtcDev, useZone }. Devolve ok e a mensagem.
function M.apply(req, run, opts)
    opts = opts or {}
    local zoneinfo = opts.zoneinfo or M.ZONEINFO
    local zoneFile = zoneinfo .. "/" .. tostring(req.zone)
    if not validZone(req.zone) or not fsutil.exists(zoneFile) then
        return false, "Fuso não encontrado neste sistema: " .. tostring(req.zone) .. ". Nada foi alterado."
    end
    local epoch = math.floor(tonumber(req.epoch) or -1)
    if epoch < 0 then return false, "Data inválida. Nada foi alterado." end
    local newZone = req.zone ~= req.oldZone
    if newZone then
        if not run("sudo -n ln -sf " .. fsutil.shellQuote(zoneFile) .. " " .. (opts.localtime or M.LOCALTIME)) then
            return false, M.FAILED
        end
        ;(opts.useZone or M.useZone)(req.zone, zoneinfo)
    end
    if not run("sudo -n date -s @" .. epoch) then return false, M.FAILED end
    local msg = "Hora ajustada"
    if fsutil.exists(opts.rtcDev or M.RTC_DEV) and not run("sudo -n hwclock -w") then
        msg = msg .. " (o relógio interno não foi gravado)"
    end
    if newZone then msg = msg .. ". O EmulationStation usa o fuso novo depois de reiniciar." end
    return true, msg
end

function M.looksWrong(year) return year < 2025 end

return M
