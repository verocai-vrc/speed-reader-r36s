-- Imagem do livro: a figura inteira ajustada à tela, legenda e crédito embaixo, zoom em L1/R1 e movimento pelo
-- direcional ou analógico. A passa para a próxima imagem (ou volta a ler depois da última); B volta a ler.
-- Galeria (opts.gallery, aberta pelo Navegar): começa em opts.start, ←/→ passam de uma para outra (sem zoom),
-- X vai até aquele ponto do texto (opts.onJump(at)) e B volta ao Navegar.
local draw = require("draw")

local M = {}
M.__index = M

M.ZOOMS = { 1, 2, 3, 4 } -- multiplicam a escala ajustada
M.MAX_FIT = 2 -- imagem pequena cresce no máximo 2×
M.PAN_SPEED = 500 -- px de tela por segundo
M.CAPTION_LINES = 5
M.TOP = 10
M.SIDE = 10
M.FOOTER_Y = draw.H - 34
M.ERROR = "Não consigo mostrar esta imagem"

local DIRS = { left = { -1, 0 }, right = { 1, 0 }, up = { 0, -1 }, down = { 0, 1 } }

function M.fitScale(iw, ih, aw, ah)
    return math.min(aw / iw, ah / ih, M.MAX_FIT)
end

-- Centro da vista (em px da imagem): no eixo em que a imagem escalada cabe, o meio; senão, sem deixar a
-- borda da imagem entrar na área.
function M.clampCenter(cx, cy, iw, ih, scale, aw, ah)
    local function axis(c, size, area)
        if size * scale <= area then return size / 2 end
        local half = area / (2 * scale)
        return math.max(half, math.min(size - half, c))
    end
    return axis(cx, iw, aw), axis(cy, ih, ah)
end

function M.counter(n, total) return n .. " de " .. total end

-- Lê a imagem de dentro do EPUB. Imagem maior que a textura máxima da GPU, ou arquivo ruim, vira erro.
function M.loadImage(bookPath, path)
    local ok, image = pcall(function()
        local a = assert(require("zip").open(bookPath))
        local data = a:read(path)
        a:close()
        assert(data, "sem dados")
        local imageData = love.image.newImageData(love.filesystem.newFileData(data, path))
        local limit = love.graphics.getSystemLimits().texturesize
        if imageData:getWidth() > limit or imageData:getHeight() > limit then
            imageData:release()
            error("maior que a textura")
        end
        local img = love.graphics.newImage(imageData)
        imageData:release()
        return img
    end)
    if ok and image then return image end
    return nil, M.ERROR
end

function M.new(opts)
    return setmetatable({ opts = opts, k = opts.start or 1 }, M)
end

function M:enter()
    self:show(math.max(1, math.min(self.k, #self.opts.images)))
end

function M:releaseImage()
    if self.image and self.image.release then self.image:release() end
    self.image = nil
end

function M:show(k)
    self:releaseImage()
    self.k, self.zoom, self.layoutFor = k, 1, nil
    local im = self.opts.images[k]
    local image, err = (self.opts.load or M.loadImage)(self.opts.bookPath, im.path)
    self.image, self.err = image, (not image) and (err or M.ERROR) or nil
    if image then self.cx, self.cy = image:getWidth() / 2, image:getHeight() / 2 end
end

function M:leave()
    self:releaseImage()
end

function M:finish(reason)
    if self.finished then return end
    self.finished = true
    self.app:pop()
    if self.opts.onDone then self.opts.onDone(reason) end
end

-- Legenda (até 5 linhas; depois fonte menor; depois reticências), crédito e a área que sobra para a imagem.
function M:layout()
    if self.layoutFor == self.k then return self.lay end
    local im = self.opts.images[self.k]
    local w = draw.W - 2 * draw.MARGIN
    local caption, credit = im.caption or "", im.credit or ""
    local font, lines = draw.ui(18), {}
    if caption ~= "" then
        lines = draw.wrap(font, caption, w)
        if #lines > M.CAPTION_LINES then
            font = draw.ui(15)
            lines = draw.wrap(font, caption, w)
        end
        if #lines > M.CAPTION_LINES then
            local cut = {}
            for i = 1, M.CAPTION_LINES do cut[i] = lines[i] end
            cut[M.CAPTION_LINES] = draw.fit(font, cut[M.CAPTION_LINES] .. " …", w)
            lines = cut
        end
    end
    local creditFont = draw.ui(13)
    local lineH = math.floor(font:getHeight() * 1.2)
    local textH = #lines * lineH + (credit ~= "" and creditFont:getHeight() + 4 or 0)
    local areaBottom = M.FOOTER_Y - 8 - (textH > 0 and textH + 8 or 0)
    self.lay = { font = font, lines = lines, lineH = lineH, credit = credit, creditFont = creditFont,
        ax = M.SIDE, ay = M.TOP, aw = draw.W - 2 * M.SIDE, ah = areaBottom - M.TOP, textY = areaBottom + 8 }
    self.layoutFor = self.k
    return self.lay
end

function M:scale()
    local l = self:layout()
    return M.fitScale(self.image:getWidth(), self.image:getHeight(), l.aw, l.ah) * M.ZOOMS[self.zoom]
end

function M:clamp()
    if not self.image then return end
    local l = self:layout()
    self.cx, self.cy = M.clampCenter(self.cx, self.cy, self.image:getWidth(), self.image:getHeight(), self:scale(),
        l.aw, l.ah)
end

function M:button(name)
    if name == "a" then
        if self.k < #self.opts.images then self:show(self.k + 1) else self:finish("fim") end
    elseif name == "b" then
        self:finish("pular")
    elseif self.opts.gallery and (name == "left" or name == "right") and self.zoom == 1 then
        local k = self.k + (name == "right" and 1 or -1)
        if k >= 1 and k <= #self.opts.images then self:show(k) end
    elseif self.opts.gallery and name == "x" and not self.finished then
        self.finished = true
        self.app:pop()
        self.opts.onJump(self.opts.images[self.k].at)
    elseif (name == "l1" or name == "r1") and self.image then
        self.zoom = math.max(1, math.min(#M.ZOOMS, self.zoom + (name == "r1" and 1 or -1)))
        self:clamp()
    end
end

-- Movimento contínuo enquanto uma direção estiver segurada (o analógico chega como direção).
function M:update(now)
    local dt = self.lastUpdate and (now - self.lastUpdate) / 1000 or 0
    self.lastUpdate = now
    if not self.image or self.zoom == 1 or dt <= 0 then return end
    local dx, dy = 0, 0
    for name, d in pairs(DIRS) do
        if self.ctx.held(name) then dx, dy = dx + d[1], dy + d[2] end
    end
    if dx == 0 and dy == 0 then return end
    local step = M.PAN_SPEED * math.min(dt, 0.1) / self:scale()
    self.cx, self.cy = self.cx + dx * step, self.cy + dy * step
    self:clamp()
end

function M:drawHints(t)
    local last = self.k >= #self.opts.images
    local list = { { "A", last and "continuar" or "próxima" }, { "B", "voltar à leitura" }, { "L1/R1", "zoom" } }
    if self.opts.gallery then list = { { "lr", "outra" }, { "X", "ir para o texto" }, { "L1/R1", "zoom" }, { "B", "voltar" } } end
    local f = draw.ui(16)
    local x, y = draw.MARGIN, M.FOOTER_Y
    for _, h in ipairs(list) do
        local bw = draw.badge(h[1], x, y, t)
        draw.print(f, h[2], x + bw + 7, y + (22 - f:getHeight()) / 2, t.subtle)
        x = x + bw + 7 + f:getWidth(h[2]) + 20
    end
    if self.image and self.zoom > 1 then
        x = x + draw.badge("lr", x, y, t) + 4
        local bw = draw.badge("ud", x, y, t)
        draw.print(f, "mover", x + bw + 7, y + (22 - f:getHeight()) / 2, t.subtle)
    end
    local counter = M.counter(self.opts.images[self.k].n or self.k, self.opts.total or #self.opts.images)
    draw.print(f, counter, draw.W - draw.MARGIN - f:getWidth(counter), y + (22 - f:getHeight()) / 2, t.subtle)
end

function M:draw()
    local t = self.ctx.theme()
    love.graphics.clear(t.background)
    local l = self:layout()
    if self.image then
        local scale = self:scale()
        local x = l.ax + l.aw / 2 - self.cx * scale
        local y = l.ay + l.ah / 2 - self.cy * scale
        love.graphics.setScissor(l.ax, l.ay, l.aw, l.ah)
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(self.image, math.floor(x + 0.5), math.floor(y + 0.5), 0, scale, scale)
        love.graphics.setScissor()
    else
        local f = draw.ui(18)
        draw.text(f, self.err or M.ERROR, l.ax, l.ay + l.ah / 2 - f:getHeight() / 2, l.aw, "center", t.subtle)
    end
    local y = l.textY
    for _, line in ipairs(l.lines) do
        draw.text(l.font, line, draw.MARGIN, y, draw.W - 2 * draw.MARGIN, "center", t.foreground)
        y = y + l.lineH
    end
    if l.credit ~= "" then
        draw.text(l.creditFont, l.credit, draw.MARGIN, y + 4, draw.W - 2 * draw.MARGIN, "center", t.subtle)
    end
    self:drawHints(t)
end

return M
