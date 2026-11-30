-- Entrada: gamepad (botões e eixos) e teclado viram nomes lógicos, com repetição ao segurar e eventos de soltar.
-- O Select é modificador: o toque chega 500 ms depois de soltar (se o Start vier antes, é a saída), segurado
-- 600 ms vira "selecthold", e Select + cima/baixo viram "select+up"/"select+down". O analógico esquerdo é o
-- direcional; o direito vira "rleft"/"rright"/"rup"/"rdown".
local M = {}
local I = {}
I.__index = I

local PAD = {
    a = "a", b = "b", x = "x", y = "y", dpup = "up", dpdown = "down", dpleft = "left", dpright = "right",
    leftshoulder = "l1", rightshoulder = "r1", back = "select", start = "start", leftstick = "l3",
    rightstick = "r3",
}
local KEYS = {
    up = "up", down = "down", left = "left", right = "right", space = "a", escape = "b", backspace = "b",
    tab = "x", c = "y", ["return"] = "start", kpenter = "start", pageup = "l1", pagedown = "r1",
    home = "l2", ["end"] = "r2", f1 = "select", v = "l3", n = "r3",
    -- o analógico direito pelo gptokeyb (saida.gptk)
    i = "rup", k = "rdown", j = "rleft", l = "rright",
}
local REPEATS = { up = true, down = true, left = true, right = true, l1 = true, r1 = true,
    rleft = true, rright = true, rup = true, rdown = true }
local PRESS, RELEASE = 0.6, 0.3
M.QUIT_WINDOW_MS = 500
M.SELECT_HOLD_MS = 600
M.R3_GUARD_MS = 250 -- clique do analógico direito logo depois de movê-lo é ignorado (foi sem querer)
local SELECT_COMBO = { up = "select+up", down = "select+down" }

function M.new(opts)
    opts = opts or {}
    return setmetatable({ delay = opts.delay or 350, interval = opts.interval or 90, holders = {}, held = {},
        queue = {}, axisState = {}, r3Blocked = {}, rightMovedAt = -math.huge }, I)
end

function I:push(name, rep)
    self.queue[#self.queue + 1] = { name = name, rep = rep or false }
end

-- Toque do Select esperando a janela da saída: entra na fila quando vence.
function I:flushSelectTap(now)
    if self.selectTapAt and now >= self.selectTapAt then
        self.selectTapAt = nil
        self:push("select", false)
    end
end

function I:press(name, source, now)
    self:flushSelectTap(now)
    if name == "r3" and now and now - self.rightMovedAt < M.R3_GUARD_MS then
        self.r3Blocked[source] = true
        return
    end
    local h = self.holders[name]
    if h then
        h[source] = true
        return
    end
    self.holders[name] = { [source] = true }
    self.held[name] = now + self.delay
    if name == "select" then
        self.selectDown, self.selectCombo, self.selectHoldSent = now, false, false
        if self.holders.start then self:push("quit", false) end
    elseif name == "start" and (self.holders.select or self.selectTapAt) then
        self.selectTapAt, self.selectCombo = nil, true
        self:push("quit", false)
    elseif self.holders.select and SELECT_COMBO[name] then
        self.selectCombo = true
        self:push(SELECT_COMBO[name], false)
        self.held[name] = nil -- sem repetição na combinação
    else
        if self.holders.select then self.selectCombo = true end
        self:push(name, false)
    end
end

function I:release(name, source, now)
    if name == "r3" and self.r3Blocked[source] then
        self.r3Blocked[source] = nil
        return
    end
    local h = self.holders[name]
    if not h then return end
    h[source] = nil
    if next(h) == nil then
        self.holders[name] = nil
        self.held[name] = nil
        if name == "select" then
            if not self.selectCombo and not self.selectHoldSent and now then
                self.selectTapAt = now + M.QUIT_WINDOW_MS
            end
            self.selectDown = nil
        end
        self.queue[#self.queue + 1] = { name = name, release = true }
    end
end

function I:gamepadPressed(button, now)
    local name = PAD[button]
    if name then self:press(name, "pad", now) end
end

function I:gamepadReleased(button, now)
    local name = PAD[button]
    if name then self:release(name, "pad", now) end
end

-- Liga/desliga um nome conforme o valor do eixo, com histerese 0,6 / 0,3.
function I:axisDirection(id, name, value, now)
    local on = self.axisState[id]
    if not on and value > PRESS then
        self.axisState[id] = true
        self:press(name, "axis:" .. id, now)
    elseif on and value < RELEASE then
        self.axisState[id] = false
        self:release(name, "axis:" .. id, now)
    end
end

function I:gamepadAxis(axis, value, now)
    if axis == "triggerleft" then
        self:axisDirection("tl", "l2", value, now)
    elseif axis == "triggerright" then
        self:axisDirection("tr", "r2", value, now)
    elseif axis == "leftx" then
        self:axisDirection("x-", "left", -value, now)
        self:axisDirection("x+", "right", value, now)
    elseif axis == "lefty" then
        self:axisDirection("y-", "up", -value, now)
        self:axisDirection("y+", "down", value, now)
    elseif axis == "rightx" or axis == "righty" then
        if math.abs(value) > RELEASE and now then self.rightMovedAt = now end
        local id = axis == "rightx" and "rx" or "ry"
        self:axisDirection(id .. "-", axis == "rightx" and "rleft" or "rup", -value, now)
        self:axisDirection(id .. "+", axis == "rightx" and "rright" or "rdown", value, now)
    end
end

function I:keyPressed(key, now)
    local name = KEYS[key]
    if name then self:press(name, "key", now) end
end

function I:keyReleased(key, now)
    local name = KEYS[key]
    if name then self:release(name, "key", now) end
end

-- Eventos desde a última chamada, incluindo as repetições devidas até `now`.
function I:poll(now)
    self:flushSelectTap(now)
    if self.selectDown and not self.selectCombo and not self.selectHoldSent
        and now - self.selectDown >= M.SELECT_HOLD_MS then
        self.selectHoldSent = true
        self:push("selecthold", false)
    end
    for name, nextAt in pairs(self.held) do
        if REPEATS[name] then
            while now >= nextAt do
                self:push(name, true)
                nextAt = nextAt + self.interval
            end
            self.held[name] = nextAt
        end
    end
    local events = self.queue
    self.queue = {}
    return events
end

-- Botão (ou direção do analógico) segurado agora.
function I:isHeld(name)
    return self.holders[name] ~= nil
end

-- Esquece tudo o que está pressionado (ao trocar de tela ou perder o foco).
function I:reset()
    self.holders, self.held, self.axisState, self.queue, self.r3Blocked = {}, {}, {}, {}, {}
    self.selectDown, self.selectTapAt = nil, nil
end

return M
