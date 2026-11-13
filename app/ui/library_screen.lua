-- Biblioteca: "Continuar" no topo e os livros da pasta books. A abre, Start ajustes, B sai.
local draw = require("draw")
local library = require("library")

local M = {}
M.__index = M
M.ROW_H, M.Y0 = 44, 58

function M.new()
    return setmetatable({ selected = 1, top = 1, rows = {} }, M)
end

function M:scan()
    local ctx = self.ctx
    local items = library.scan(ctx.paths.books, ctx.store)
    local rows = {}
    local last = ctx.cfg.lastBook
    if last then
        for _, it in ipairs(items) do
            if it.rel == last and it.progress then
                rows[1] = { item = it, continue = true }
                break
            end
        end
    end
    for _, it in ipairs(items) do rows[#rows + 1] = { item = it } end
    self.rows, self.count = rows, #items
    self.visible = math.floor((draw.H - 44 - M.Y0) / M.ROW_H)
    self.selected = math.max(1, math.min(self.selected, #rows))
    self.top = draw.scrollTop(self.selected, self.top, self.visible, #rows)
end

function M:enter() self:scan() end
function M:resume() self.selected, self.top = 1, 1; self:scan() end

function M:move(delta)
    if #self.rows == 0 then return end
    self.selected = math.max(1, math.min(#self.rows, self.selected + delta))
    self.top = draw.scrollTop(self.selected, self.top, self.visible, #self.rows)
end

function M:button(name)
    if name == "up" then self:move(-1)
    elseif name == "down" then self:move(1)
    elseif name == "l1" then self:move(-self.visible)
    elseif name == "r1" then self:move(self.visible)
    elseif name == "a" and self.rows[self.selected] then
        self.app:push(require("loading_screen").new(self.rows[self.selected].item))
    elseif name == "start" then self.app:push(require("settings_screen").new())
    elseif name == "b" then self.app:quit()
    end
end

function M:draw()
    local t = self.ctx.theme()
    love.graphics.clear(t.background)
    draw.header("Livros", t, self.count == 1 and "1 livro" or (self.count .. " livros"))
    if #self.rows == 0 then
        local f = draw.ui(21)
        local w = draw.W - 2 * 48
        local y = 150
        for _, para in ipairs({
            "Nenhum livro encontrado.",
            "Copie arquivos .epub, .txt ou .rsvp para a pasta books do cartão (EASYROMS/books) e abra o Leitor de novo.",
        }) do
            for _, line in ipairs(draw.wrap(f, para, w)) do
                draw.text(f, line, 48, y, w, "center", t.foreground)
                y = y + math.floor(f:getHeight() * 1.3)
            end
            y = y + 16
        end
        draw.hints({ { "Start", "ajustes" }, { "B", "sair" } }, t)
        return
    end
    local f, small = draw.ui(20), draw.ui(15)
    draw.list(self.rows, self.selected, self.top, M.Y0, M.ROW_H, self.visible, t, function(row, x, y, w, h, selected)
        local it = row.item
        local right = it.progress and (math.floor(it.progress * 100) .. "%") or "novo"
        local rw = small:getWidth(right)
        local ty = y + (h - f:getHeight()) / 2
        draw.print(small, right, x + w - rw, y + (h - small:getHeight()) / 2,
            it.progress and t.subtle or t.muted)
        local title = it.title
        local color = selected and t.foreground or t.subtle
        if row.continue then
            local label = "Continuar: "
            local lw = draw.print(f, label, x, ty, t.accent)
            draw.text(f, title, x + lw, ty, w - rw - 16 - lw, "left", color)
        else
            draw.text(f, title, x, ty, w - rw - 16, "left", color)
        end
        if it.progress and not row.continue then
            draw.color(t.progressTrack)
            love.graphics.rectangle("fill", x, y + h - 5, w - rw - 16, 2)
            draw.color(t.accent)
            love.graphics.rectangle("fill", x, y + h - 5, (w - rw - 16) * it.progress, 2)
        end
    end)
    draw.hints({ { "A", "abrir" }, { "ud", "escolher" }, { "Start", "ajustes" }, { "B", "sair" } }, t)
end

return M
