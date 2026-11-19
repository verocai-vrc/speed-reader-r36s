-- Visão de página: o parágrafo com a palavra atual em destaque. ←/→ troca de parágrafo, A lê dali, Y mostra as
-- imagens do parágrafo (marcadas com um ícone no lugar delas).
local draw = require("draw")

local M = {}
M.__index = M
M.FONT_SIZE = 24
M.TOP, M.BOTTOM = 68, 410
M.WINDOW = 1500 -- palavras desenhadas no máximo de um parágrafo enorme
M.ICON_W, M.ICON_H = 24, 18

-- opts.peek: desenhada por cima da leitura enquanto X está segurado (sem botões próprios).
function M.new(reader, opts)
    return setmetatable({ reader = reader, book = reader.book, peek = opts and opts.peek }, M)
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
    -- imagens do trecho; as que ficam depois da última palavra do livro entram no último parágrafo
    local images, iconAt = {}, {}
    local lastAt = last == self.book:count() and last + 1 or last
    for _, im in ipairs(self.book.images) do
        if im.at >= first and im.at <= lastAt then
            images[#images + 1] = im
            iconAt[im.at] = true
        end
    end
    self.images = images
    self.noteAt = {}
    for _, n in ipairs(self.book:notesIn(first, last)) do self.noteAt[n.at] = true end
    local font = draw.font(self.ctx.cfg.font, M.FONT_SIZE)
    local space = font:getWidth(" ")
    local maxW = draw.W - 2 * draw.MARGIN
    local lines, line, x = {}, {}, 0
    local hlLine
    local function place(item, ww)
        if x > 0 and x + ww > maxW then
            lines[#lines + 1] = line
            line, x = {}, 0
        end
        item.x = x
        line[#line + 1] = item
        x = x + ww + space
    end
    for i = first, last do
        if iconAt[i] then place({ icon = true }, M.ICON_W) end
        local w = self.book.words[i]
        place({ i = i, text = w }, font:getWidth(w) + (self.noteAt[i] and draw.noteDotW(font:getHeight()) or 0))
        if i == hl then hlLine = #lines + 1 end
    end
    if iconAt[last + 1] then place({ icon = true }, M.ICON_W) end
    if #line > 0 then lines[#lines + 1] = line end
    self.lines, self.font = lines, font
    self.lineH = math.floor(font:getHeight() * 1.5)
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
    elseif name == "y" and #self.images > 0 then
        -- A e B na tela de imagem voltam para cá; a leitura não anda
        self.app:push(require("image_screen").new({ images = self.images, total = #self.book.images,
            bookPath = self.reader.item.path, onDone = function() end }))
    elseif name == "r3" then
        local notes = self.book:notesIn(self.first, self.last)
        if #notes > 0 then
            self.app:push(require("note_screen").new(notes, 1))
        else
            self.toast = { text = "Nenhuma nota neste parágrafo", untilT = self.ctx.now() + 1500 }
        end
    elseif name == "b" then self.app:pop()
    end
end

-- Ícone de imagem desenhado com formas (as fontes não têm o glifo): moldura, montanhas e sol.
local function imageIcon(x, y, w, h, color)
    draw.color(color)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", x, y, w, h, 3, 3)
    love.graphics.polygon("fill", x + 3, y + h - 3, x + w * 0.38, y + h * 0.42, x + w * 0.66, y + h - 3)
    love.graphics.polygon("fill", x + w * 0.5, y + h - 3, x + w * 0.72, y + h * 0.58, x + w - 3, y + h - 3)
    love.graphics.circle("fill", x + w * 0.74, y + h * 0.3, h * 0.12)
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
            if w.icon then
                imageIcon(x, y + (self.font:getHeight() - M.ICON_H) / 2, M.ICON_W, M.ICON_H, t.accent)
            elseif w.i == self.highlight then
                draw.color(t.surfaceActive)
                love.graphics.rectangle("fill", x - 4, y - 2, self.font:getWidth(w.text) + 8, self.font:getHeight() + 4, 4, 4)
                draw.color(t.accent)
            else
                draw.color(t.foreground)
            end
            if not w.icon then
                local italic = self.book:isItalic(w.i)
                draw.wordPrint(self.font, w.text, x, y, italic)
                if self.noteAt[w.i] then
                    local fh = self.font:getHeight()
                    draw.noteDot(x + self.font:getWidth(w.text) + (italic and fh * 0.1 or 0), y, fh, t)
                end
            end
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
    if self.peek then
        draw.hints({ { "X", "solte para voltar" } }, t)
        return
    end
    local hints = { { "A", "ler daqui" }, { "lr", "parágrafo" }, { "ud", "rolar" } }
    if #self.images > 0 then hints[#hints + 1] = { "Y", "imagem" } end
    if next(self.noteAt) then hints[#hints + 1] = { "R3", "nota" } end
    hints[#hints + 1] = { "B", "voltar" }
    draw.hints(hints, t)
    if self.toast and self.ctx.now() < self.toast.untilT then draw.toast(self.toast.text, t) end
end

return M
