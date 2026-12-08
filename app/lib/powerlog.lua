-- Registro de energia (dados/energia.txt): uma linha por minuto e uma a cada evento (início, dormir, acordou,
-- desligar, saída, erro) com bateria, corrente, memória livre, memória do Lua e temperatura. Cada linha vai para o
-- cartão na hora (fsync): se o console apagar de repente, a última linha mostra como estavam a bateria e a memória.
local fsutil = require("fsutil")
local battery = require("battery")

local M = {}
M.__index = M

M.EVERY_MS = 60000
M.MAX_BYTES = 512 * 1024 -- passou disso, vira energia.txt.1 (só uma cópia velha)

local function readLine(path)
    if not path then return nil end
    local f = io.open(path, "r")
    if not f then return nil end
    local line = f:read("*l")
    f:close()
    return line
end

local function number(path) return tonumber((readLine(path) or ""):match("^%s*(%-?[%d%.]+)")) end

local function memAvailableKb(path)
    local f = path and io.open(path, "r")
    if not f then return nil end
    local data = f:read("*a")
    f:close()
    return tonumber(data:match("MemAvailable:%s*(%d+)"))
end

-- opts: file; root (pasta do power_supply); meminfo, uptime, temp (caminhos); wall() → epoch; luaKb() → KB;
-- date(fmt, t) → texto; everyMs; maxBytes.
function M.new(opts)
    opts = opts or {}
    local root = opts.root or "/sys/class/power_supply"
    return setmetatable({
        file = opts.file, bat = battery.findRoot(root),
        meminfo = opts.meminfo or "/proc/meminfo", uptime = opts.uptime or "/proc/uptime",
        temp = opts.temp or "/sys/class/thermal/thermal_zone0/temp",
        wall = opts.wall or os.time, luaKb = opts.luaKb or function() return collectgarbage("count") end,
        date = opts.date or os.date, everyMs = opts.everyMs or M.EVERY_MS, maxBytes = opts.maxBytes or M.MAX_BYTES,
    }, M)
end

local function fmt(v, pattern) return v and string.format(pattern, v) or "?" end

-- A linha do registro, sem o \n.
function M:line(name, state, detail)
    state = state or {}
    local b = self.bat
    local up = number(self.uptime)
    local uv = b and number(b .. "/voltage_now")
    local ua = b and number(b .. "/current_now")
    local mem = memAvailableKb(self.meminfo)
    local mc = number(self.temp)
    local parts = {
        self.date("%Y-%m-%d %H:%M:%S", self.wall()), name,
    }
    if detail and detail ~= "" then parts[#parts + 1] = detail end
    parts[#parts + 1] = "up=" .. fmt(up and math.floor(up + 0.5), "%ds")
    parts[#parts + 1] = "bat=" .. fmt(b and number(b .. "/capacity"), "%d%%")
    parts[#parts + 1] = "v=" .. fmt(uv and uv / 1e6, "%.3f")
    parts[#parts + 1] = "ma=" .. fmt(ua and math.floor(ua / 1000 + 0.5), "%d")
    parts[#parts + 1] = "st=" .. ((b and readLine(b .. "/status")) or "?")
    parts[#parts + 1] = "livre=" .. fmt(mem and math.floor(mem / 1024), "%dMB")
    parts[#parts + 1] = "lua=" .. string.format("%.1fMB", (self.luaKb() or 0) / 1024)
    parts[#parts + 1] = "temp=" .. fmt(mc and mc / 1000, "%.1fC")
    parts[#parts + 1] = "lendo=" .. (state.reading and "1" or "0")
    return table.concat(parts, " ")
end

function M:write(text)
    if not self.file then return false end
    local size = fsutil.size(self.file)
    if size and size > 0 and size + #text > self.maxBytes then
        os.remove(self.file .. ".1")
        os.rename(self.file, self.file .. ".1")
    end
    return fsutil.appendSync(self.file, text)
end

-- Um evento agora (`detail` opcional, ex.: "dormiu 3600s").
function M:event(name, state, detail)
    local ok, line = pcall(self.line, self, name, state, detail)
    if ok then pcall(self.write, self, line .. "\n") end
end

-- Uma vez por quadro: grava a amostra do minuto quando chega a hora.
function M:tick(nowMs, state)
    if self.nextAt and nowMs < self.nextAt then return end
    self.nextAt = nowMs + self.everyMs
    self:event("minuto", state)
end

return M
