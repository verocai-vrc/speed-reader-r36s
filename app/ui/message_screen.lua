-- Mensagem com "A: OK". opts: { title, confirm = "rótulo do A", cancel = "rótulo do B", onOk, onCancel }.
local draw = require("draw")

local M = {}
M.__index = M

function M.new(text, opts)
    return setmetatable({ text = text, opts = opts or {} }, M)
end

function M:button(name)
    if name == "a" then
        self.app:pop()
        if self.opts.onOk then self.opts.onOk() end
    elseif name == "b" then
        self.app:pop()
        local cb = self.opts.onCancel or (not self.opts.cancel and self.opts.onOk)
        if cb then cb() end
    end
end

function M:draw()
    local t = self.ctx.theme()
    love.graphics.clear(t.background)
    local f = draw.ui(22)
    local w = draw.W - 2 * 48
    local lines = draw.wrap(f, self.text, w)
    local lh = math.floor(f:getHeight() * 1.3)
    local title = self.opts.title
    local h = #lines * lh + (title and 44 or 0)
    local y = math.floor((draw.H - 40 - h) / 2)
    if title then
        draw.text(draw.ui(26), title, 48, y, w, "center", t.accent)
        y = y + 44
    end
    for _, line in ipairs(lines) do
        draw.text(f, line, 48, y, w, "center", t.foreground)
        y = y + lh
    end
    local hints = { { "A", self.opts.confirm or "OK" } }
    if self.opts.cancel then hints[2] = { "B", self.opts.cancel } end
    draw.hints(hints, t)
end

return M
