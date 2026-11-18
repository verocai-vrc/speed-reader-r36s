-- Entrada: gamepad (botões e eixos) e teclado viram nomes lógicos, com repetição ao segurar.
local M = {}
local I = {}
I.__index = I

local PAD = {
    a = "a", b = "b", x = "x", y = "y", dpup = "up", dpdown = "down", dpleft = "left", dpright = "right",
    leftshoulder = "l1", rightshoulder = "r1", back = "select", start = "start",
}
local KEYS = {
    up = "up", down = "down", left = "left", right = "right", space = "a", escape = "b", backspace = "b",
    tab = "x", c = "y", ["return"] = "start", kpenter = "start", pageup = "l1", pagedown = "r1",
    home = "l2", ["end"] = "r2", f1 = "select",
}
local REPEATS = { up = true, down = true, left = true, right = true, l1 = true, r1 = true }
local PRESS, RELEASE = 0.6, 0.3
M.QUIT_WINDOW_MS = 500

function M.new(opts)
    opts = opts or {}
    return setmetatable({ delay = opts.delay or 350, interval = opts.interval or 90, holders = {}, held = {},
        queue = {}, axisState = {}, lastSelect = nil }, I)
end

function I:push(name, rep)
    self.queue[#self.queue + 1] = { name = name, rep = rep or false }
end

function I:press(name, source, now)
    local h = self.holders[name]
    if h then
        h[source] = true
        return
    end
    self.holders[name] = { [source] = true }
    self.held[name] = now + self.delay
    self:push(name, false)
    if name == "select" then
        self.lastSelect = now
        if self.holders.start then self:push("quit", false) end
    elseif name == "start" then
        if self.holders.select or (self.lastSelect and now - self.lastSelect <= M.QUIT_WINDOW_MS) then
            self.queue[#self.queue].name = "quit"
            self.lastSelect = nil
        end
    end
end

function I:release(name, source)
    local h = self.holders[name]
    if not h then return end
    h[source] = nil
    if next(h) == nil then
        self.holders[name] = nil
        self.held[name] = nil
    end
end

function I:gamepadPressed(button, now)
    local name = PAD[button]
    if name then self:press(name, "pad", now) end
end

function I:gamepadReleased(button)
    local name = PAD[button]
    if name then self:release(name, "pad") end
end

-- Liga/desliga um nome conforme o valor do eixo, com histerese 0,6 / 0,3.
function I:axisDirection(id, name, value, now)
    local on = self.axisState[id]
    if not on and value > PRESS then
        self.axisState[id] = true
        self:press(name, "axis:" .. id, now)
    elseif on and value < RELEASE then
        self.axisState[id] = false
        self:release(name, "axis:" .. id)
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
    end
end

function I:keyPressed(key, now)
    local name = KEYS[key]
    if name then self:press(name, "key", now) end
end

function I:keyReleased(key)
    local name = KEYS[key]
    if name then self:release(name, "key") end
end

-- Eventos desde a última chamada, incluindo as repetições devidas até `now`.
function I:poll(now)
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
    self.holders, self.held, self.axisState, self.queue = {}, {}, {}, {}
end

return M
