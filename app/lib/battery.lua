-- Bateria: porcentagem, status e tensão do sysfs (o mesmo arquivo que o EmulationStation lê), avisos de bateria
-- fraca e estimativa de quanto falta de leitura, aprendida com a queda por hora de app acordado.
local fsutil = require("fsutil")
local store = require("store")

local M = {}
M.__index = M

M.EVERY_MS = 10000
M.WEIGHT = 0.3 -- peso de cada medida nova na média da taxa
M.MIN_DROPS = 3 -- pontos de queda medidos antes de confiar na taxa
M.SLEEP_GAP_S = 10 -- relógio de parede andou isso a mais que o do app: o console dormiu
M.MAX_RATE = 60 -- %/h; mais que isso é salto do medidor (recalibração), não consumo

local function readLine(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local line = f:read("*l")
    f:close()
    return line
end

-- Pasta da bateria como o ES acha: o primeiro nome com "bat"; senão `root/battery`, se existir.
function M.findRoot(root)
    local names = fsutil.list(root)
    table.sort(names)
    for _, name in ipairs(names) do
        if name:lower():find("bat", 1, true) then return root .. "/" .. name end
    end
    if fsutil.exists(root .. "/battery") then return root .. "/battery" end
    return nil
end

-- "~5 h", "~1h30" ou "~40 min" (minutos em múltiplos de 10, no mínimo 10).
function M.formatHours(h)
    if h >= 2 then return "~" .. math.floor(h + 0.5) .. " h" end
    if h >= 1 then
        local mins = math.floor((h - 1) * 6 + 0.5) * 10
        if mins >= 60 then return "~2 h" end
        if mins == 0 then return "~1 h" end
        return string.format("~1h%02d", mins)
    end
    local mins = math.max(10, math.floor(h * 6 + 0.5) * 10)
    if mins >= 60 then return "~1 h" end
    return "~" .. mins .. " min"
end

function M.new(opts)
    opts = opts or {}
    local self = setmetatable({
        root = opts.root or "/sys/class/power_supply", file = opts.file,
        readAt = -math.huge, drops = 0, warned = {},
    }, M)
    self.dir = M.findRoot(self.root)
    if self.file then
        local saved = store.parse(fsutil.readAll(self.file))
        if saved and type(saved.rate) == "number" and saved.rate > 0 then
            self.rate, self.drops = saved.rate, M.MIN_DROPS
        end
    end
    return self
end

function M:pct() return self.value end
function M:status() return self.state end
function M:voltage() return self.volts end
function M:charging() return self.state == "Charging" end
function M:full() return self.state == "Full" end
function M:refresh() self.readAt = -math.huge end

-- Lê carga, status e tensão agora, sem aprender a taxa nem gastar os avisos (o diagnóstico usa).
function M:read()
    if not self.dir then return end
    self.value = tonumber(readLine(self.dir .. "/capacity") or "")
    self.state = readLine(self.dir .. "/status")
    local uv = tonumber(readLine(self.dir .. "/voltage_now") or "")
    self.volts = uv and uv / 1000000 or nil
end

-- Relê só o status (carregando?), sem mexer na carga, na taxa nem nos avisos: o descanso usa fora da leitura.
function M:readStatus()
    if not self.dir then return nil end
    self.state = readLine(self.dir .. "/status") or self.state
    return self.state
end

-- O console dormiu `seconds`: a queda desde a última medida não conta na taxa.
function M:sleptFor(_)
    self.ref = nil
end

local function discharging(self)
    return self.state ~= "Charging" and self.state ~= "Full"
end

-- Horas de leitura que a carga atual dá, ou nil sem taxa confiável (ou carregando).
function M:estimate()
    if not self.value or not self.rate or self.drops < M.MIN_DROPS or not discharging(self) then return nil end
    return self.value / self.rate
end

function M:estimateText()
    local h = self:estimate()
    return h and M.formatHours(h) or nil
end

function M:learn(nowMs)
    if not discharging(self) then
        self.ref = nil
        return
    end
    local ref = self.ref
    if ref and self.value < ref.pct then
        local hours = (nowMs - ref.t) / 3600000
        local drop = ref.pct - self.value
        local r = hours > 0 and drop / hours or math.huge
        if r <= M.MAX_RATE then
            self.rate = self.rate and (self.rate * (1 - M.WEIGHT) + r * M.WEIGHT) or r
            self.drops = self.drops + drop
        end
        self.ref = { pct = self.value, t = nowMs }
    elseif not ref or self.value > ref.pct then
        self.ref = { pct = self.value, t = nowMs }
    end
end

-- Avisos de 10% e 5% uma vez cada enquanto descarrega; carregar os rearma.
function M:warning()
    local w = self.warned
    if not discharging(self) then w.w10, w.w5 = false, false end
    if not self.value or self.state ~= "Discharging" then return nil end
    if self.value <= 5 and not w.w5 then
        w.w5, w.w10 = true, true
        return "Bateria em 5% — o progresso está salvo"
    end
    if self.value <= 10 and not w.w10 then
        w.w10 = true
        local est = self:estimateText()
        return "Bateria em 10%" .. (est and (" · " .. est .. " de leitura") or "")
    end
    return nil
end

-- Relê a cada EVERY_MS (ou logo depois de `refresh`); devolve o aviso de bateria fraca a mostrar agora, ou nil.
function M:update(nowMs, wallS)
    if self.lastNow and wallS and self.lastWall then
        local gap = (wallS - self.lastWall) - (nowMs - self.lastNow) / 1000
        if gap > M.SLEEP_GAP_S then self:sleptFor(gap) end
    end
    self.lastNow, self.lastWall = nowMs, wallS
    if nowMs - self.readAt < M.EVERY_MS or not self.dir then return nil end
    self.readAt = nowMs
    self:read()
    if not self.value then return nil end
    self:learn(nowMs)
    return self:warning()
end

-- Grava a taxa aprendida (só depois de confiável) para a próxima sessão.
function M:save()
    if not self.file or not self.rate or self.drops < M.MIN_DROPS then return end
    local f = io.open(self.file, "w")
    if not f then return end
    f:write(store.serialize({ rate = self.rate }))
    f:close()
end

return M
