-- Ajustes › Sistema › Diagnóstico: o texto do diag.lua, rolável, e o teste do despertador do RTC (A): programa o
-- RTC para daqui a 60 s, avisa, põe o console para dormir e, ao acordar, diz se acordou sozinho ou pelo botão.
local diag = require("diag")
local draw = require("draw")

local M = {}
M.__index = M
M.SLEEP_DELAY_MS = 3000
M.TEST_S = 60
M.AUTO_MIN_S, M.AUTO_MAX_S = 50, 120
M.TOP, M.BOTTOM = 62, 424
M.NOTICE = "O console vai dormir agora e deve acordar sozinho em 1 minuto. Se não acordar, aperte o botão de energia."

-- opts (testes): wall() (relógio de parede), now (epoch para o texto), rtc (pasta do RTC).
function M.new(opts)
    return setmetatable({ opts = opts or {}, top = 1 }, M)
end

function M:enter() self:refresh() end

function M:refresh()
    self.lines = diag.lines(self.ctx, { now = self.opts.now, rtc = self.opts.rtc })
    self.rows = nil
end

function M:canTest() return self.ctx.power ~= nil and self.ctx.power:hasRtc() end

function M:wall() return self.opts.wall and self.opts.wall() or os.time() end

function M:startTest()
    if not self.ctx.power:armIn(self:wall(), M.TEST_S, self.ctx.now()) then
        self.result = "Não consegui programar o despertador."
        return
    end
    self.result = nil
    self.sleepAt = self.ctx.now() + M.SLEEP_DELAY_MS
end

-- O aviso fica na tela por SLEEP_DELAY_MS; depois grava tudo e dorme.
function M:busy() return self.sleepAt ~= nil end

function M:update(now)
    if not self.sleepAt or now < self.sleepAt then return end
    self.sleepAt = nil
    if self.app.saveAll then self.app:saveAll() end
    if self.ctx.power:suspend() then
        self.testing = true
    else
        self.ctx.power:clearAlarm()
        self.result = "Não consegui pôr o console para dormir (sem permissão)."
    end
end

function M:wake(info)
    if not self.testing then return end
    self.testing = false
    local s = math.floor((info.slept or 0) + 0.5)
    local auto = s >= M.AUTO_MIN_S and s <= M.AUTO_MAX_S
    self.result = (auto and "Acordou sozinho depois de " or "Acordou pelo botão depois de ") .. s .. " s"
    self:refresh()
end

-- Linhas desenháveis: o texto quebrado na largura, e o resultado do teste no fim.
function M:layout()
    if self.rows then return self.rows end
    local f = draw.ui(18)
    local rows = {}
    local w = draw.W - 2 * draw.MARGIN - 8
    for _, line in ipairs(self.lines) do
        for k, part in ipairs(draw.wrap(f, line, w)) do rows[#rows + 1] = { text = part, indent = k > 1 } end
    end
    if self.result then
        rows[#rows + 1] = { gap = true }
        rows[#rows + 1] = { text = self.result, accent = true }
    end
    self.rows = rows
    return rows
end

function M:visible() return math.floor((M.BOTTOM - M.TOP) / 26) end

function M:button(name)
    if self.sleepAt then
        if name == "b" then -- desistiu antes de dormir
            self.sleepAt = nil
            self.ctx.power:clearAlarm()
        end
        return
    end
    if name == "up" then self.top = math.max(1, self.top - 1)
    elseif name == "down" then
        self.top = math.min(math.max(1, #self:layout() - self:visible() + 1), self.top + 1)
    elseif name == "a" and self:canTest() then
        self:startTest()
        self.rows = nil
    elseif name == "b" then self.app:pop()
    end
end

function M:draw()
    local t = self.ctx.theme()
    love.graphics.clear(t.background)
    draw.header("Diagnóstico", t)
    if self.sleepAt then
        local f = draw.ui(22)
        local lines = draw.wrap(f, M.NOTICE, draw.W - 2 * 48)
        local lh = math.floor(f:getHeight() * 1.3)
        local y = math.floor((draw.H - #lines * lh) / 2)
        for _, l in ipairs(lines) do
            draw.text(f, l, 48, y, draw.W - 2 * 48, "center", t.foreground)
            y = y + lh
        end
        draw.hints({ { "B", "cancelar" } }, t)
        return
    end
    local f = draw.ui(18)
    local rows = self:layout()
    local y = M.TOP
    for k = self.top, math.min(#rows, self.top + self:visible() - 1) do
        local r = rows[k]
        if r.text then
            draw.print(f, r.text, draw.MARGIN + (r.indent and 16 or 0), y, r.accent and t.accent or t.foreground)
        end
        y = y + 26
    end
    local hints = {}
    if #rows > self:visible() then hints[#hints + 1] = { "ud", "rolar" } end
    if self:canTest() then hints[#hints + 1] = { "A", "testar despertador" } end
    hints[#hints + 1] = { "B", "voltar" }
    draw.hints(hints, t)
end

return M
