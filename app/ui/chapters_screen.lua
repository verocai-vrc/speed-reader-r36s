-- Lista de capítulos: ↑/↓ e L1/R1 movem, A salta para o capítulo, B volta. O atual vem marcado.
local draw = require("draw")

local M = {}
M.__index = M
M.ROW_H, M.Y0 = 40, 58

function M.new(reader)
    return setmetatable({ reader = reader, book = reader.book }, M)
end

function M:enter()
    self.current = self.book:chapterOf(self.reader.session:index()) or 1
    self.selected = self.current
    self.visible = math.floor((draw.H - 44 - M.Y0) / M.ROW_H)
    self.top = 1
    self.top = draw.scrollTop(self.selected, math.max(1, self.selected - math.floor(self.visible / 2)), self.visible,
        #self.book.chapters)
end

function M:move(delta)
    local n = #self.book.chapters
    self.selected = math.max(1, math.min(n, self.selected + delta))
    self.top = draw.scrollTop(self.selected, self.top, self.visible, n)
end

function M:button(name)
    if name == "up" then self:move(-1)
    elseif name == "down" then self:move(1)
    elseif name == "l1" then self:move(-self.visible)
    elseif name == "r1" then self:move(self.visible)
    elseif name == "a" then
        self.reader.session:seek(self.book.chapters[self.selected].first)
        self.app:pop()
    elseif name == "b" then self.app:pop()
    end
end

function M:draw()
    local t = self.ctx.theme()
    love.graphics.clear(t.background)
    local n = #self.book.chapters
    draw.header("Capítulos", t, self.selected .. "/" .. n)
    local f, small = draw.font(self.ctx.cfg.font, 20), draw.ui(16)
    local count = self.book:count()
    draw.list(self.book.chapters, self.selected, self.top, M.Y0, M.ROW_H, self.visible, t,
        function(ch, x, y, w, h, selected)
            local i = self:indexOf(ch)
            local pct = math.floor((ch.first - 1) / math.max(1, count) * 100) .. "%"
            local pw = small:getWidth(pct)
            draw.print(small, pct, x + w - pw, y + (h - small:getHeight()) / 2, t.subtle)
            local tx = x + 22
            if i == self.current then
                draw.color(t.accent)
                love.graphics.circle("fill", x + 7, y + h / 2, 5)
            end
            draw.text(f, ch.title, tx, y + (h - f:getHeight()) / 2, w - pw - 36, "left",
                selected and t.foreground or (i == self.current and t.accent or t.subtle))
        end)
    draw.hints({ { "A", "ir" }, { "ud", "escolher" }, { "L1/R1", "página" }, { "B", "voltar" } }, t)
end

function M:indexOf(ch)
    if not self.idx then
        self.idx = {}
        for i, c in ipairs(self.book.chapters) do self.idx[c] = i end
    end
    return self.idx[ch]
end

return M
