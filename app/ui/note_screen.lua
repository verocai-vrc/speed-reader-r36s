-- Tela de nota: o texto de uma nota do livro, na fonte de leitura. ↑/↓ rolam, ←/→ trocam de nota, A e B voltam.
local draw = require("draw")

local M = {}
M.__index = M
M.FONT_SIZE = 24
M.TOP, M.BOTTOM = 68, 430

-- notes = { { label, text }, ... } na ordem do texto; start = a nota mostrada primeiro.
function M.new(notes, start)
    return setmetatable({ notes = notes, k = math.max(1, math.min(start or 1, #notes)) }, M)
end

function M:enter() self:show(self.k) end

function M:show(k)
    self.k = k
    self.font = draw.font(self.ctx.cfg.font, M.FONT_SIZE)
    local note = self.notes[k]
    self.lines = draw.wrap(self.font, note and note.text or "", draw.W - 2 * draw.MARGIN - 8)
    self.lineH = math.floor(self.font:getHeight() * 1.4)
    self.visible = math.max(1, math.floor((M.BOTTOM - M.TOP) / self.lineH))
    self.top = 1
end

function M:scroll(d)
    self.top = math.max(1, math.min(self.top + d, math.max(1, #self.lines - self.visible + 1)))
end

function M:button(name)
    if name == "up" then self:scroll(-1)
    elseif name == "down" then self:scroll(1)
    elseif name == "l1" then self:scroll(-self.visible)
    elseif name == "r1" then self:scroll(self.visible)
    elseif name == "left" and self.k > 1 then self:show(self.k - 1)
    elseif name == "right" and self.k < #self.notes then self:show(self.k + 1)
    elseif name == "a" or name == "b" then self.app:pop()
    end
end

function M:draw()
    local t = self.ctx.theme()
    love.graphics.clear(t.background)
    local note = self.notes[self.k] or {}
    local title = (note.label and note.label ~= "") and ("Nota " .. note.label) or "Nota"
    draw.header(title, t, #self.notes > 1 and (self.k .. " de " .. #self.notes) or nil)
    for j = 0, self.visible - 1 do
        local line = self.lines[self.top + j]
        if not line then break end
        draw.print(self.font, line, draw.MARGIN, M.TOP + j * self.lineH, t.foreground)
    end
    if #self.lines > self.visible then
        local trackH = self.visible * self.lineH
        local thumbH = math.max(18, trackH * self.visible / #self.lines)
        local thumbY = M.TOP + (trackH - thumbH) * ((self.top - 1) / math.max(1, #self.lines - self.visible))
        draw.color(t.progressTrack)
        love.graphics.rectangle("fill", draw.W - 8, M.TOP, 3, trackH)
        draw.color(t.subtle)
        love.graphics.rectangle("fill", draw.W - 8, thumbY, 3, thumbH)
    end
    local hints = {}
    if #self.notes > 1 then hints[#hints + 1] = { "lr", "outra nota" } end
    if #self.lines > self.visible then hints[#hints + 1] = { "ud", "rolar" } end
    hints[#hints + 1] = { "B", "voltar" }
    draw.hints(hints, t)
end

return M
