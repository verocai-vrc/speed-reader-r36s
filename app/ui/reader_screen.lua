-- Leitura RSVP: uma palavra por vez, com o centro da letra de foco na âncora.
local draw = require("draw")
local pacing = require("pacing")
local session = require("session")
local utf8util = require("utf8util")

local M = {}
M.__index = M

M.MAX_WORD_WIDTH = draw.W - 2 * draw.MARGIN -- 600 px
M.MIN_FONT = 16
M.WORD_CENTER_Y = 228
M.BATTERY_FILE = "/sys/class/power_supply/battery/capacity"
M.BATTERY_EVERY_MS = 30000

function M.new(item, book)
    return setmetatable({ item = item, book = book }, M)
end

function M:enter()
    local cfg, store = self.ctx.cfg, self.ctx.store
    local p = store:loadProgress(self.item.key)
    if p and type(p.wpm) == "number" then cfg.wpm = math.max(pacing.WPM_MIN, math.min(pacing.WPM_MAX, p.wpm)) end
    self.session = session.new(self.book, cfg, p and p.index or 1)
    cfg.lastBook = self.item.rel
    store:saveConfig(cfg)
    self.batteryAt = -math.huge
    self:save(self.ctx.now())
end

function M:save(now)
    local s = self.session
    self.ctx.store:saveProgress(self.item.key, { index = s:index(), wpm = self.ctx.cfg.wpm, lastRead = os.time(),
        title = self.book.title ~= "" and self.book.title or self.item.title, count = self.book:count() })
    s:saved(now)
end

function M:leave()
    self.session:pause()
    self:save(self.ctx.now())
    self.ctx.store:saveConfig(self.ctx.cfg)
end

-- Outra tela entrou por cima: pausa e grava.
function M:cover()
    self.session:pause()
    self:save(self.ctx.now())
end

function M:update(now)
    local s = self.session
    s:update(now)
    if s:shouldSave(now) then self:save(now) end
end

function M:button(name, rep, now)
    local s = self.session
    if name == "a" then s:toggle(now)
    elseif name == "up" then s:adjustWpm(1)
    elseif name == "down" then s:adjustWpm(-1)
    elseif name == "left" then s:sentence(-1)
    elseif name == "right" then s:sentence(1)
    elseif name == "l1" then s:paragraph(-1)
    elseif name == "r1" then s:paragraph(1)
    elseif name == "l2" then s:chapter(-1)
    elseif name == "r2" then s:chapter(1)
    elseif name == "x" and not rep then self.app:push(require("page_screen").new(self))
    elseif name == "y" and not rep then
        if #self.book.chapters == 0 then
            self.app:push(require("message_screen").new("Este livro não tem capítulos marcados."))
        else
            self.app:push(require("chapters_screen").new(self))
        end
    elseif name == "start" then self.app:push(require("settings_screen").new())
    elseif name == "b" then self.app:pop()
    end
end

-- ===== desenho =====

-- Fonte da palavra: o tamanho escolhido, reduzido em passos de 8 px até a palavra caber.
function M.wordFont(cfg, word)
    local size = cfg.fontSize
    local f = draw.font(cfg.font, size)
    while size > M.MIN_FONT and f:getWidth(word) > M.MAX_WORD_WIDTH do
        size = math.max(M.MIN_FONT, size - 8)
        f = draw.font(cfg.font, size)
    end
    return f
end

-- Partes da palavra (antes, foco, depois) e o x onde desenhá-la para o foco cair em anchorX.
function M.layoutWord(font, word, anchorX)
    local focus = pacing.focusOffset(word) or 1
    local _, after = utf8util.decodeAt(word, focus)
    local pre, fch, post = word:sub(1, focus - 1), word:sub(focus, after - 1), word:sub(after)
    local center = font:getWidth(pre .. fch) - font:getWidth(fch) / 2
    local x = anchorX - center
    local w = font:getWidth(word)
    if x + w > draw.W - draw.MARGIN then x = draw.W - draw.MARGIN - w end
    if x < draw.MARGIN then x = draw.MARGIN end
    return pre, fch, post, math.floor(x + 0.5)
end

function M:battery(now)
    if now - self.batteryAt >= M.BATTERY_EVERY_MS then
        self.batteryAt = now
        local f = io.open(M.BATTERY_FILE, "r")
        self.batteryPct = f and tonumber(f:read("*l") or "") or nil
        if f then f:close() end
    end
    return self.batteryPct
end

-- B volta à biblioteca; aberto direto pelo ES, B sai do app.
function M.backLabel(ctx) return ctx.direct and "sair" or "voltar" end

local function remaining(ms)
    local minutes = math.ceil(ms / 60000)
    if minutes >= 60 then return string.format("faltam %dh%02d", math.floor(minutes / 60), minutes % 60) end
    if minutes <= 0 then return "fim" end
    return "faltam " .. minutes .. " min"
end
M.remaining = remaining

function M:drawTop(t, now)
    local f = draw.ui(18)
    local right = draw.W - draw.MARGIN
    local clock = os.date("%H:%M")
    right = right - f:getWidth(clock)
    draw.print(f, clock, right, 12, t.subtle)
    local pct = self:battery(now)
    if pct then
        right = right - 12 - 34
        draw.battery(right, 15, pct, t)
    end
    local title = self.book.title ~= "" and self.book.title or self.item.title
    local c = self.book:chapterOf(self.session:index())
    if c then title = title .. " · " .. self.book.chapters[c].title end
    draw.text(f, title, draw.MARGIN, 12, right - draw.MARGIN - 16, "left", t.subtle)
end

function M:drawBottom(t)
    local s, cfg = self.session, self.ctx.cfg
    local f = draw.ui(18)
    local y = draw.H - 34
    local left = cfg.wpm .. " ppm"
    local right = remaining(s:remainingMs())
    draw.print(f, left, draw.MARGIN, y, t.subtle)
    local rw = f:getWidth(right)
    draw.print(f, right, draw.W - draw.MARGIN - rw, y, t.subtle)
    local bx = draw.MARGIN + f:getWidth("1000 ppm") + 16
    local bw = draw.W - draw.MARGIN - f:getWidth("faltam 00h00") - 16 - bx
    draw.progressBar(bx, y + f:getHeight() / 2 - 3, bw, 6, s:progress(), t)
end

function M:draw()
    local t, cfg, s = self.ctx.theme(), self.ctx.cfg, self.session
    local now = self.ctx.now()
    love.graphics.clear(t.background)
    self:drawTop(t, now)

    local word = s:word()
    local font = M.wordFont(cfg, word)
    local anchorX = math.floor(draw.W * cfg.anchor / 100 + 0.5)
    local fh = font:getHeight()
    local wordY = M.WORD_CENTER_Y - fh / 2
    -- guias: linhas horizontais com um entalhe na âncora
    local half = math.max(fh / 2 + 14, 46)
    local gTop, gBottom = M.WORD_CENTER_Y - half, M.WORD_CENTER_Y + half
    love.graphics.setLineWidth(2)
    draw.color(t.guide)
    love.graphics.line(draw.MARGIN, gTop, draw.W - draw.MARGIN, gTop)
    love.graphics.line(draw.MARGIN, gBottom, draw.W - draw.MARGIN, gBottom)
    draw.color(t.guideFocus)
    love.graphics.line(anchorX, gTop, anchorX, gTop + 14)
    love.graphics.line(anchorX, gBottom - 14, anchorX, gBottom)

    if word ~= "" then
        local pre, fch, post, x = M.layoutWord(font, word, anchorX)
        local fg, focus = t.foreground, cfg.focusHighlight and t.accent or t.foreground
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.setFont(font)
        love.graphics.print({ fg, pre, focus, fch, fg, post }, x, math.floor(wordY + 0.5))
    end

    if not s:playing() then self:drawPaused(t, gTop, gBottom) end
    self:drawBottom(t)
end

function M:drawPaused(t, gTop, gBottom)
    local s, words = self.session, self.book.words
    local f = draw.font(self.ctx.cfg.font, 22)
    local y = gBottom + 18
    local anchorX = math.floor(draw.W * self.ctx.cfg.anchor / 100 + 0.5)
    local prev, nxt = words[s:index() - 1], words[s:index() + 1]
    if prev then draw.text(f, prev, draw.MARGIN, y, anchorX - draw.MARGIN - 24, "right", t.phantom) end
    if nxt then draw.text(f, nxt, anchorX + 24, y, draw.W - draw.MARGIN - anchorX - 24, "left", t.phantom) end

    -- indicador de pausa: triângulo desenhado + "A para ler" (ou recomeçar no fim)
    local hf = draw.ui(20)
    local label = s:atEnd() and "Fim do livro · A recomeça" or "A para ler"
    local w = 22 + 10 + hf:getWidth(label)
    local x = (draw.W - w) / 2
    local cy = gTop - 34
    draw.triangle(x + 11, cy, 20, "right", t.accent)
    draw.print(hf, label, x + 32, cy - hf:getHeight() / 2, t.subtle)

    draw.hints({ { "X", "página" }, { "Y", "capítulos" }, { "lr", "frase" }, { "Start", "ajustes" }, { "B", M.backLabel(self.ctx) } },
        t, draw.H - 74)
end

return M
