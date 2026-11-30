-- Energia: o descanso do leitor (escurece e suspende o console quando largado), a detecção de que o sistema
-- dormiu (o relógio de parede anda e o monotônico não) e o despertador do RTC, que acorda o console depois de N horas
-- dormindo para o app desligá-lo.
local fsutil = require("fsutil")

local M = {}
M.WAKE_GAP_S = 10
M.DIM_BEFORE_MS = 30000
M.ALARM_EVERY_MS = 60000
M.POWEROFF_MARGIN_S = 120 -- desliga se dormiu pelo menos N h menos isto...
M.POWEROFF_LATE_S = 600 -- ...e no máximo N h mais isto (depois disso, quem acordou foi a pessoa)
M.DEFAULT_MINUTES = 10
M.TIMEOUT_FILE = "/home/ark/.config/.TIMEOUT"
M.RTC = "/sys/class/rtc/rtc0"

local P = {}
P.__index = P

-- opts: run(cmd) → ok; cfg (sleepAfter, poweroffAfterH); timeoutFile; rtc (pasta, ou false sem RTC);
-- enabled = false deixa tudo parado (fora do console).
function M.new(opts)
    opts = opts or {}
    local rtc = opts.rtc
    if rtc == nil then rtc = M.RTC end
    return setmetatable({
        run = opts.run or function() return false end, cfg = opts.cfg or {},
        timeoutFile = opts.timeoutFile or M.TIMEOUT_FILE, rtc = rtc or nil, enabled = opts.enabled ~= false,
        dimmed = false,
    }, P)
end

-- Minutos da suspensão automática do ArkOS (~/.config/.TIMEOUT); sem o arquivo, 10.
function P:systemMinutes()
    if not self.minutes then
        local n = tonumber((fsutil.readAll(self.timeoutFile) or ""):match("%-?%d+"))
        self.minutes = (n and n > 0) and n or M.DEFAULT_MINUTES
    end
    return self.minutes
end

-- Tempo largado até dormir, em ms, ou nil ("nunca").
function P:timeoutMs()
    local v = self.cfg.sleepAfter
    if v == "nunca" then return nil end
    local n = tonumber(v)
    if not n then n = self:systemMinutes() end
    return n * 60000
end

function P:hasRtc()
    if self.rtcOk == nil then self.rtcOk = self.rtc ~= nil and fsutil.exists(self.rtc .. "/wakealarm") end
    return self.rtcOk
end

-- Horas para desligar dormindo, ou nil (sem RTC, "Nunca" ou parado).
function P:poweroffHours()
    local h = tonumber(self.cfg.poweroffAfterH) or 0
    if not self.enabled or h <= 0 or not self:hasRtc() then return nil end
    return h
end

-- Um quadro: devolve { slept = segundos } se o sistema dormiu desde o anterior.
function P:frame(nowMs, wallS)
    local last, lastWall = self.mono, self.wall
    self.mono, self.wall = nowMs, wallS
    if not last then return nil end
    local slept = (wallS - lastWall) - (nowMs - last) / 1000
    if slept < M.WAKE_GAP_S then return nil end
    self.lastActivity = nowMs -- a contagem do descanso recomeça
    if self.dimmed then self.wantUndim = true end
    self.alarmAt = nil -- reprograma já
    local h = self:poweroffHours()
    if h and slept >= h * 3600 - M.POWEROFF_MARGIN_S and slept <= h * 3600 + M.POWEROFF_LATE_S then
        self.sleptTooLong = true
    end
    return { slept = slept }
end

-- O relógio do sistema foi acertado de propósito: o próximo quadro não conta como sono.
function P:resync()
    self.mono, self.wall = nil, nil
end

-- Um botão: conta como atividade. Devolve true se a tela estava escurecida (o aperto só acende).
function P:activity(nowMs)
    self.lastActivity = nowMs
    if self.dimmed then
        self.wantUndim = true
        return true
    end
    return false
end

local function tee(self, value)
    return self.run("echo " .. value .. " | sudo -n tee " .. fsutil.shellQuote(self.rtc .. "/wakealarm"))
end

-- Arma o despertador para daqui a `seconds`, contados no relógio do próprio RTC ("+N": funciona mesmo se o RTC e o
-- sistema discordam, ou se o RTC guarda a hora local). Zera antes (o RTC não aceita trocar um alarme armado), num
-- sudo só; `background` não espera o comando (lendo, um sudo no meio do quadro atrasaria a palavra).
local function arm(self, seconds, background)
    local q = fsutil.shellQuote(self.rtc .. "/wakealarm")
    local cmd = "sudo -n sh -c " .. fsutil.shellQuote("echo 0 > " .. q .. " && echo +" .. seconds .. " > " .. q)
    self.armed = true
    return self.run(background and (cmd .. " >/dev/null 2>&1 &") or cmd)
end

-- Programa o despertador para daqui a N horas.
function P:armAlarm(wallS, background)
    local h = self:poweroffHours()
    if not h then return false end
    return arm(self, h * 3600, background)
end

-- Teste do Diagnóstico: despertador para daqui a `seconds`; o descanso não o regrava durante um minuto.
function P:armIn(wallS, seconds, nowMs)
    if not self.enabled or not self:hasRtc() then return false end
    self.alarmAt = nowMs
    return arm(self, math.floor(seconds))
end

function P:clearAlarm()
    if not self.armed then return false end
    self.armed, self.alarmAt = false, nil
    return tee(self, 0)
end

-- Uma vez por quadro. state: { reading, charging }. Devolve "dim", "undim", "sleep", "poweroff" ou nil.
function P:tick(nowMs, wallS, state)
    if not self.enabled then return nil end
    state = state or {}
    if self.sleptTooLong then
        self.sleptTooLong = nil
        return "poweroff"
    end
    if self:poweroffHours() and (not self.alarmAt or nowMs - self.alarmAt >= M.ALARM_EVERY_MS) then
        self.alarmAt = nowMs
        self:armAlarm(wallS, state.reading)
    end
    if state.reading or not self.lastActivity then self.lastActivity = nowMs end
    if self.wantUndim then
        self.wantUndim, self.dimmed = false, false
        return "undim"
    end
    local timeout = self:timeoutMs()
    if not timeout then return nil end
    local idle = nowMs - self.lastActivity
    if idle >= timeout and not state.charging and self:canSuspend() then
        self.lastActivity, self.dimmed = nowMs, false -- quem chama volta o brilho antes de suspender
        self.resting = true
        return "sleep"
    end
    if idle >= timeout - M.DIM_BEFORE_MS and not self.dimmed then
        self.dimmed = true
        return "dim"
    end
    return nil
end

-- O sudo funciona sem senha? (perguntado uma vez; sem ele, o descanso só escurece)
function P:canSuspend()
    if self.sudoOk == nil then self.sudoOk = self.run("sudo -n true") and true or false end
    return self.sudoOk
end

-- Suspende o sistema. Se o descanso pediu e falhou, a tela continua escura e a próxima tentativa espera o tempo
-- inteiro.
function P:suspend()
    if not self.enabled then return false end
    local resting = self.resting
    self.resting = nil
    local ok = self.run("sudo -n systemctl suspend")
    if not ok and resting then self.dimmed = true end
    return ok and true or false
end

function P:poweroff()
    if not self.enabled then return false end
    return self.run("sudo -n systemctl poweroff") and true or false
end

return M
