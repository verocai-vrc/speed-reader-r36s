-- Detalhes do livro (X na biblioteca): capa, título, autor e números do livro, com as ações Ler, Recomeçar do
-- início e Marcar como lido / não lido. ↑/↓ escolhem a ação, A faz, B volta.
local draw = require("draw")
local fsutil = require("fsutil")

local M = {}
M.__index = M
M.ACTIONS_Y, M.ACTION_H = 300, 40
M.TOAST_MS = 1500

function M.new(item)
    return setmetatable({ item = item, selected = 1 }, M)
end

function M:enter()
    self.progress = self.ctx.store:loadProgress(self.item.key)
    self:buildActions()
    local dataDir = self.ctx.store.dir
    self.cover = dataDir and require("covers").load(self.item, dataDir) or nil
end

function M:leave()
    if self.cover and self.cover.release then self.cover:release() end
    self.cover = nil
end

function M:buildActions()
    local it = self.item
    local list = { { label = "Ler", run = function() self:read() end } }
    if self.progress and it.progress then
        list[#list + 1] = { label = "Recomeçar do início", run = function() self:restart() end }
    end
    list[#list + 1] = { label = it.finished and "Marcar como não lido" or "Marcar como lido",
        run = function() self:toggleFinished() end }
    self.actions = list
    self.selected = math.min(self.selected, #list)
end

function M:read()
    self.app:pop()
    self.app:push(require("loading_screen").new(self.item))
end

function M:restart()
    local p = self.progress
    p.index, p.finished = 1, false
    self.ctx.store:saveProgress(self.item.key, p)
    self.item.progress, self.item.finished = 0, false
    self:read()
end

function M:toggleFinished()
    local it = self.item
    local p = self.progress or { index = 1, title = it.title }
    p.finished = not it.finished
    p.lastRead = os.time()
    self.ctx.store:saveProgress(it.key, p)
    self.progress, it.finished, it.lastRead = p, p.finished, p.lastRead
    self:buildActions()
    self.toast = { text = p.finished and "Marcado como lido" or "Marcado como não lido", untilT = self.ctx.now() + M.TOAST_MS }
end

function M:button(name)
    if name == "up" then self.selected = math.max(1, self.selected - 1)
    elseif name == "down" then self.selected = math.min(#self.actions, self.selected + 1)
    elseif name == "a" then self.actions[self.selected].run()
    elseif name == "b" then self.app:pop()
    end
end

-- 123456 → "123.456"
function M.thousands(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1."):reverse()
    return (out:gsub("^%.", ""))
end

local function sizeText(bytes)
    if bytes >= 1024 * 1024 then return (string.format("%.1f MB", bytes / 1048576):gsub("%.", ",")) end
    return math.max(1, math.floor(bytes / 1024 + 0.5)) .. " KB"
end

-- Linhas de informação: completas para livro já aberto, só o arquivo para livro novo.
function M:infoLines()
    local it = self.item
    local fmt = (it.ext or ""):upper()
    if not it.words then
        return { fmt .. " · " .. sizeText(fsutil.size(it.path) or 0), "", "Abra o livro para ver os detalhes." }
    end
    local lines = { fmt .. " · " .. M.thousands(it.words) .. " palavras" }
    local parts = {}
    if it.chapters and it.chapters > 0 then parts[#parts + 1] = it.chapters .. (it.chapters == 1 and " capítulo" or " capítulos") end
    if it.pagesLabel then parts[#parts + 1] = it.pagesLabel .. " páginas" end
    if it.images and it.images > 0 then parts[#parts + 1] = it.images .. (it.images == 1 and " imagem" or " imagens") end
    if #parts > 0 then lines[#lines + 1] = table.concat(parts, " · ") end
    local read = "Lido " .. math.floor((it.progress or 0) * 100) .. "%"
    if it.finished then read = "Lido"
    elseif it.remainingMs then read = read .. " · " .. require("reader_screen").remaining(it.remainingMs) end
    lines[#lines + 1] = read
    if it.lastRead then lines[#lines + 1] = "Última leitura: " .. os.date("%d/%m/%Y", it.lastRead) end
    return lines
end

function M:draw()
    local t = self.ctx.theme()
    love.graphics.clear(t.background)
    local it = self.item
    local cw, ch = 120, 170
    draw.cover(self.cover, it.title, draw.MARGIN, 24, cw, ch, t)
    local x = draw.MARGIN + cw + 20
    local w = draw.W - draw.MARGIN - x
    local tf = draw.ui(22)
    local y = 24
    local titleLines = draw.wrap(tf, it.title, w)
    for k = 1, math.min(3, #titleLines) do
        draw.text(tf, titleLines[k], x, y, w, "left", t.foreground)
        y = y + math.floor(tf:getHeight() * 1.15)
    end
    if (it.author or "") ~= "" then
        y = y + 2
        draw.text(draw.ui(18), it.author, x, y, w, "left", t.muted)
        y = y + 28
    end
    y = y + 8
    local f = draw.ui(16)
    for _, line in ipairs(self:infoLines()) do
        draw.text(f, line, x, y, w, "left", t.subtle)
        y = y + math.floor(f:getHeight() * 1.35)
    end
    local af = draw.ui(20)
    for k, a in ipairs(self.actions) do
        local ay = M.ACTIONS_Y + (k - 1) * M.ACTION_H
        if k == self.selected then
            draw.color(t.surfaceActive)
            love.graphics.rectangle("fill", draw.MARGIN - 8, ay, draw.W - 2 * draw.MARGIN + 16, M.ACTION_H - 4, 6, 6)
            draw.color(t.accent)
            love.graphics.rectangle("fill", draw.MARGIN - 8, ay, 4, M.ACTION_H - 4, 2, 2)
        end
        draw.text(af, a.label, draw.MARGIN + 4, ay + (M.ACTION_H - 4 - af:getHeight()) / 2, draw.W - 2 * draw.MARGIN,
            "left", k == self.selected and t.foreground or t.muted)
    end
    draw.hints({ { "A", "escolher" }, { "ud", "ação" }, { "B", "voltar" } }, t)
    if self.toast and self.ctx.now() < self.toast.untilT then draw.toast(self.toast.text, t) end
end

return M
