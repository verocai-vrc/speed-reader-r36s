-- Biblioteca: "Continuar" no topo e as seções Lendo, Novos e Terminados, com capa, autor e tempo. ↑/↓ escolhem,
-- ←/→ pulam uma tela, A abre, X mostra os detalhes, Start ajustes, B sai. Gera uma capa por quadro.
local draw = require("draw")
local library = require("library")
local covers = require("covers")

local M = {}
M.__index = M
M.ROW_H, M.HEAD_H, M.Y0 = 60, 30, 56
M.COVER_W, M.COVER_H = 40, 56
M.BOTTOM = draw.H - 44
M.SUMMARY_MS = 4000

function M.new()
    return setmetatable({ selected = 1, top = 1, rows = {}, coverImages = {} }, M)
end

local function height(row) return row.header and M.HEAD_H or M.ROW_H end

function M:scan()
    local ctx = self.ctx
    local items = library.scan(ctx.paths.books, ctx.store)
    self.rows, self.count = library.sections(items, ctx.cfg.lastBook), #items
    self.coverQueue = {}
    for _, it in ipairs(items) do
        if covers.missing(it, ctx.store.dir) then self.coverQueue[#self.coverQueue + 1] = it end
    end
    self.selected = math.max(1, math.min(self.selected, #self.rows))
    if self.rows[self.selected] and self.rows[self.selected].header then self:move(1) end
    self:keepVisible()
end

function M:enter() self:scan() end

-- Gerando capas: cada uma aparece quando fica pronta.
function M:busy() return self.coverQueue ~= nil and #self.coverQueue > 0 end
function M:resume()
    self.selected, self.top = 1, 1
    self:scan()
    -- resumo da leitura que acabou de fechar: 4 s ou até um botão
    if self.ctx.sessionSummary then
        self.summary = { text = self.ctx.sessionSummary, untilT = self.ctx.now() + M.SUMMARY_MS }
        self.ctx.sessionSummary = nil
    end
end

function M:leave()
    for _, img in pairs(self.coverImages) do if img and img.release then img:release() end end
    self.coverImages = {}
end

-- Ajusta `top` para a linha escolhida (e o cabeçalho logo acima dela) caber na tela.
function M:keepVisible()
    local sel = self.selected
    local first = (self.rows[sel - 1] and self.rows[sel - 1].header) and sel - 1 or sel
    if first < self.top then self.top = first end
    while true do
        local h = 0
        for i = self.top, sel do h = h + height(self.rows[i] or {}) end
        if h <= M.BOTTOM - M.Y0 or self.top >= sel then break end
        self.top = self.top + 1
    end
    self.top = math.max(1, self.top)
end

-- Anda `steps` livros (pula cabeçalhos).
function M:move(steps)
    local dir = steps < 0 and -1 or 1
    local i = self.selected
    for _ = 1, math.abs(steps) do
        local j = i + dir
        while self.rows[j] and self.rows[j].header do j = j + dir end
        if not self.rows[j] then break end
        i = j
    end
    self.selected = i
    self:keepVisible()
end

function M:pageSize() return math.max(1, math.floor((M.BOTTOM - M.Y0) / M.ROW_H) - 1) end

function M:button(name)
    if self.summary then
        local open = self.ctx.now() < self.summary.untilT
        self.summary = nil
        if open then return end -- o botão só fecha o cartão
    end
    local row = self.rows[self.selected]
    if name == "up" then self:move(-1)
    elseif name == "down" then self:move(1)
    elseif name == "left" then self:move(-self:pageSize())
    elseif name == "right" then self:move(self:pageSize())
    elseif name == "a" and row and row.item then
        self.app:push(require("loading_screen").new(row.item))
    elseif name == "x" and row and row.item then
        self.app:push(require("details_screen").new(row.item))
    elseif name == "y" then self.app:push(require("stats_screen").new())
    elseif name == "start" then self.app:push(require("settings_screen").new())
    elseif name == "b" then self.app:quit()
    end
end

-- Uma capa por quadro, para a biblioteca não travar.
function M:update()
    local queue = self.coverQueue
    if not queue or #queue == 0 then return end
    local it = table.remove(queue, 1)
    if covers.make(it, self.ctx.store.dir) then self.coverImages[it.key] = nil end
end

function M:coverOf(it)
    local img = self.coverImages[it.key]
    if img == nil then
        img = covers.load(it, self.ctx.store.dir) or false
        self.coverImages[it.key] = img
    end
    return img or nil
end

-- "Ana Teste · faltam 3h10", "novo", "lido em 19/11".
function M.subtitle(it)
    local status
    if it.finished then status = it.lastRead and ("lido em " .. os.date("%d/%m", it.lastRead)) or "lido"
    elseif not it.progress then status = "novo"
    elseif it.remainingMs then status = require("reader_screen").remaining(it.remainingMs)
    end
    local parts = {}
    if (it.author or "") ~= "" then parts[#parts + 1] = it.author end
    if status then parts[#parts + 1] = status end
    return table.concat(parts, " · ")
end

-- Canto direito do item: "42% · p. 89/624", "42% · ~p. 12/412", "42%" ou "" (novo ou lido).
function M.progressText(it)
    if not it.progress or it.finished then return "" end
    local text = math.floor(it.progress * 100) .. "%"
    if it.pageLabel and it.pagesLabel then
        local approx = it.pageLabel:sub(1, 1) == "~"
        text = text .. " · " .. (approx and "~" or "") .. "p. " .. it.pageLabel:gsub("^~", "") .. "/"
            .. it.pagesLabel:gsub("^~", "")
    end
    return text
end

function M:drawItem(row, y, selected, t)
    local it = row.item
    local x, w, h = draw.MARGIN + 4, draw.W - 2 * draw.MARGIN - 8, M.ROW_H - 4
    if selected then
        draw.color(t.surfaceActive)
        love.graphics.rectangle("fill", draw.MARGIN - 8, y, draw.W - 2 * draw.MARGIN + 16, h, 6, 6)
        draw.color(t.accent)
        love.graphics.rectangle("fill", draw.MARGIN - 8, y, 4, h, 2, 2)
    end
    draw.cover(self:coverOf(it), it.title, x, y + (h - M.COVER_H) / 2, M.COVER_W, M.COVER_H, t)
    local f, small = draw.ui(20), draw.ui(15)
    local right = M.progressText(it)
    local rw = small:getWidth(right)
    draw.print(small, right, x + w - rw, y + 10, t.subtle)
    local tx = x + M.COVER_W + 12
    local tw = x + w - tx - rw - 12
    local color = selected and t.foreground or t.muted
    local ty = y + 7
    if row.continue then
        local lw = draw.print(f, "Continuar: ", tx, ty, t.accent)
        draw.text(f, it.title, tx + lw, ty, tw - lw, "left", color)
    else
        draw.text(f, it.title, tx, ty, tw, "left", color)
    end
    draw.text(small, M.subtitle(it), tx, y + 33, x + w - tx, "left", t.subtle)
    if it.progress and not it.finished then
        draw.color(t.progressTrack)
        love.graphics.rectangle("fill", tx, y + h - 3, x + w - tx, 2)
        draw.color(t.accent)
        love.graphics.rectangle("fill", tx, y + h - 3, (x + w - tx) * it.progress, 2)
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
    local y = M.Y0
    local i = self.top
    local head = draw.ui(15)
    while self.rows[i] and y + height(self.rows[i]) <= M.BOTTOM do
        local row = self.rows[i]
        if row.header then
            draw.print(head, row.header:upper(), draw.MARGIN, y + M.HEAD_H - head:getHeight() - 6, t.accent)
        else
            self:drawItem(row, y, i == self.selected, t)
        end
        y = y + height(row)
        i = i + 1
    end
    if self.top > 1 or self.rows[i] then -- barra de rolagem pela posição da linha escolhida
        local trackH = M.BOTTOM - M.Y0 - 8
        local frac = (self.selected - 1) / math.max(1, #self.rows - 1)
        draw.color(t.progressTrack)
        love.graphics.rectangle("fill", draw.W - 8, M.Y0, 3, trackH)
        draw.color(t.subtle)
        love.graphics.rectangle("fill", draw.W - 8, M.Y0 + (trackH - 24) * frac, 3, 24)
    end
    draw.hints({ { "A", "abrir" }, { "X", "detalhes" }, { "Y", "estatísticas" }, { "Start", "ajustes" },
        { "B", "sair" } }, t)
    if self.summary and self.ctx.now() < self.summary.untilT then self:drawSummary(t) end
end

function M:drawSummary(t)
    local f = draw.ui(18)
    local w = math.min(draw.W - 2 * draw.MARGIN, f:getWidth(self.summary.text) + 48)
    local h = 56
    local x, y = math.floor((draw.W - w) / 2), draw.H - 44 - h - 16
    draw.color(t.surfaceActive)
    love.graphics.rectangle("fill", x, y, w, h, 12, 12)
    draw.color(t.accent)
    love.graphics.rectangle("fill", x, y, 4, h, 2, 2)
    draw.text(f, self.summary.text, x + 16, y + (h - f:getHeight()) / 2, w - 32, "center", t.foreground)
end

return M
