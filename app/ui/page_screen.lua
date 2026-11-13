-- Visão de página: o parágrafo com a palavra atual em destaque. ←/→ troca de parágrafo, A lê dali.
local draw = require("draw")

local M = {}
M.__index = M
M.FONT_SIZE = 24
M.TOP, M.BOTTOM = 60, 404
M.WINDOW = 1500 -- palavras desenhadas no máximo de um parágrafo enorme

function M.new(reader)
    return setmetatable({ reader = reader, book = reader.book }, M)
end

function M:enter()
    local i = self.reader.session:index()
    self.highlight = i
    self:show(self.book:paragraphOf(i))
end

-- Monta as linhas do parágrafo p com a posição de cada palavra.
function M:show(p)
    self.p = p
    local first, last = self.book:paragraphRange(p)
    local hl = self.highlight
    local inside = hl and hl >= first and hl <= last
    if last - first + 1 > M.WINDOW then
        local from = inside and math.max(first, hl - 300) or first
        first, last = from, math.min(last, from + M.WINDOW - 1)
    end
    self.first, self.last = first, last
    local font = draw.font(self.ctx.cfg.font, M.FONT_SIZE)
    local space = font:getWidth(" ")
    local maxW = draw.W - 2 * draw.MARGIN
    local lines, line, x = {}, {}, 0
    local hlLine
    for i = first, last do
        local w = self.book.words[i]
        local ww = font:getWidth(w)
        if x > 0 and x + ww > maxW then
            lines[#lines + 1] = line
            line, x = {}, 0
        end
        line[#line + 1] = { i = i, text = w, x = x }
        if i == hl then hlLine = #lines + 1 end
        x = x + ww + space
    end
    if #line > 0 then lines[#lines + 1] = line end
    self.lines, self.font = lines, font
    self.lineH = math.floor(font:getHeight() * 1.35)
    self.visible = math.floor((M.BOTTOM - M.TOP) / self.lineH)
    self.top = 1
    if hlLine then self.top = math.max(1, hlLine - math.floor(self.visible / 3)) end
    self:clampTop()
end

function M:clampTop()
    self.top = math.max(1, math.min(self.top, math.max(1, #self.lines - self.visible + 1)))
end

function M:button(name)
    local n = #self.book.paraStarts
    if name == "left" and self.p > 1 then self:show(self.p - 1)
    elseif name == "right" and self.p < n then self:show(self.p + 1)
    elseif name == "up" then self.top = self.top - 1; self:clampTop()
    elseif name == "down" then self.top = self.top + 1; self:clampTop()
    elseif name == "l1" then self.top = self.top - self.visible; self:clampTop()
    elseif name == "r1" then self.top = self.top + self.visible; self:clampTop()
    elseif name == "a" then
        local target = self.first
        if self.highlight and self.highlight >= self.first and self.highlight <= self.last then target = self.highlight end
        local s = self.reader.session
        s:seek(target)
        self.app:pop()
        s:play(self.ctx.now())
    elseif name == "b" then self.app:pop()
    end
end

function M:draw()
    local t = self.ctx.theme()
    love.graphics.clear(t.background)
    local c = self.book:chapterOf(self.first)
    local title = c and self.book.chapters[c].title or (self.book.title ~= "" and self.book.title or "Página")
    draw.header(title, t, self.p .. " / " .. #self.book.paraStarts)
    love.graphics.setFont(self.font)
    for k = 0, self.visible - 1 do
        local line = self.lines[self.top + k]
        if not line then break end
        local y = M.TOP + k * self.lineH
        for _, w in ipairs(line) do
            local x = draw.MARGIN + w.x
            if w.i == self.highlight then
                draw.color(t.surfaceActive)
                love.graphics.rectangle("fill", x - 4, y - 2, self.font:getWidth(w.text) + 8, self.font:getHeight() + 4, 4, 4)
                draw.color(t.accent)
            else
                draw.color(t.foreground)
            end
            love.graphics.print(w.text, x, y)
        end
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
    draw.hints({ { "A", "ler daqui" }, { "lr", "parágrafo" }, { "ud", "rolar" }, { "B", "voltar" } }, t)
end

return M
