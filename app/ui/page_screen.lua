-- Visão de página: o parágrafo com a palavra atual em destaque. O analógico direito move um cursor palavra a palavra
-- (e de linha em linha), ←/→ troca de parágrafo, A lê a partir do cursor, Y mostra as imagens do parágrafo (marcadas
-- com um ícone no lugar delas).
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
    self.reading, self.cursor = i, i
    self:show(self.book:paragraphOf(i))
end

-- Palavra sob o cursor.
function M:cursorWord()
    return self.book.words[self.cursor] or ""
end

-- Monta as linhas do parágrafo p com a posição de cada palavra.
function M:show(p)
    self.p = p
    local first, last = self.book:paragraphRange(p)
    local cur = self.cursor
    local inside = cur and cur >= first and cur <= last
    if last - first + 1 > M.WINDOW then
        -- parágrafo enorme: só uma janela de WINDOW palavras, com o cursor perto do começo dela
        local from = inside and math.max(first, math.min(cur - math.floor(M.WINDOW / 5), last - M.WINDOW + 1)) or first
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
    local lineOf, itemOf = {}, {}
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
        local item = { i = i, text = w, w = font:getWidth(w) }
        place(item, item.w + (self.noteAt[i] and draw.noteDotW(font:getHeight()) or 0))
        lineOf[i], itemOf[i] = #lines + 1, item
    end
    if iconAt[last + 1] then place({ icon = true }, M.ICON_W) end
    if #line > 0 then lines[#lines + 1] = line end
    self.lines, self.font, self.lineOf, self.itemOf = lines, font, lineOf, itemOf
    self.lineH = math.floor(font:getHeight() * 1.5)
    self.visible = math.floor((M.BOTTOM - M.TOP) / self.lineH)
    self.top = 1
    local cl = lineOf[cur]
    if cl then self.top = math.max(1, cl - math.floor(self.visible / 3)) end
    self:clampTop()
end

function M:clampTop()
    self.top = math.max(1, math.min(self.top, math.max(1, #self.lines - self.visible + 1)))
end

-- Primeira linha com palavras a partir de `k`, andando `dir`, sem sair de [lo, hi].
local function lineWithWords(lines, k, dir, lo, hi)
    while k >= lo and k <= hi do
        for _, w in ipairs(lines[k]) do if w.i then return k end end
        k = k + dir
    end
    return nil
end

-- Palavra da linha k com o centro mais perto de `cx`.
function M:closestIn(k, cx)
    local best, bestD
    for _, w in ipairs(self.lines[k]) do
        if w.i then
            local d = math.abs(w.x + w.w / 2 - cx)
            if not bestD or d < bestD then best, bestD = w.i, d end
        end
    end
    return best
end

function M:cursorCenter()
    local item = self.itemOf[self.cursor]
    return item and (item.x + item.w / 2) or 0
end

-- Rolagem acompanha o cursor: a linha dele fica visível.
function M:followCursor()
    local l = self.lineOf[self.cursor]
    if not l then return end
    if l < self.top then self.top = l
    elseif l > self.top + self.visible - 1 then self.top = l - self.visible + 1 end
    self:clampTop()
end

-- Põe o cursor na palavra i; fora do trecho desenhado, monta o parágrafo (ou a janela) dela.
function M:moveTo(i)
    if i < 1 or i > self.book:count() then return end
    self.cursor = i
    if i < self.first or i > self.last then self:show(self.book:paragraphOf(i)) end
    self:followCursor()
end

function M:moveWord(dir)
    self:moveTo(self.cursor + dir)
end

-- Linha de cima ou de baixo, na palavra mais perto na horizontal; da primeira ou última linha, o parágrafo vizinho.
function M:moveLine(dir)
    local l = self.lineOf[self.cursor]
    local k = l and lineWithWords(self.lines, l + dir, dir, 1, #self.lines)
    if k then
        self:moveTo(self:closestIn(k, self:cursorCenter()))
    else
        self:moveTo(dir > 0 and self.last + 1 or self.first - 1)
    end
end

-- Rola `delta` linhas; se o cursor saiu da tela, vai para a primeira ou a última linha visível.
function M:scroll(delta)
    self.top = self.top + delta
    self:clampTop()
    local l = self.lineOf[self.cursor]
    if not l then return end
    local lastVisible = math.min(#self.lines, self.top + self.visible - 1)
    local k
    if l < self.top then k = lineWithWords(self.lines, self.top, 1, self.top, lastVisible)
    elseif l > lastVisible then k = lineWithWords(self.lines, lastVisible, -1, self.top, lastVisible) end
    if k then self.cursor = self:closestIn(k, self:cursorCenter()) end
end

-- ←/→ do direcional: parágrafo vizinho, cursor na primeira palavra dele.
function M:paragraphStep(dir)
    local p = self.p + dir
    if p < 1 or p > #self.book.paraStarts then return end
    self.cursor = self.book.paraStarts[p]
    self:show(p)
end

function M:button(name)
    if name == "left" then self:paragraphStep(-1)
    elseif name == "right" then self:paragraphStep(1)
    elseif name == "rleft" or name == "rright" then self:moveWord(name == "rright" and 1 or -1)
    elseif name == "rup" or name == "rdown" then self:moveLine(name == "rdown" and 1 or -1)
    elseif name == "up" then self:scroll(-1)
    elseif name == "down" then self:scroll(1)
    elseif name == "l1" then self:scroll(-self.visible)
    elseif name == "r1" then self:scroll(self.visible)
    elseif name == "a" then
        local target = self.first
        if self.cursor and self.cursor >= self.first and self.cursor <= self.last then target = self.cursor end
        local s = self.reader.session
        -- cursor movido: lê exatamente da palavra escolhida; sem mexer, a retomada volta ao começo da frase como antes
        if target == self.cursor and self.cursor ~= self.reading then s:seekExact(target) else s:seek(target) end
        self.app:pop()
        s:play(self.ctx.now())
    elseif name == "y" and #self.images > 0 then
        -- A e B na tela de imagem voltam para cá; a leitura não anda
        self.app:push(require("image_screen").new({ images = self.images, total = #self.book.images,
            bookPath = self.reader.item.path, onDone = function() end }))
    elseif name == "r3" then
        -- consulta a palavra do cursor; as notas do parágrafo ficam na aba Nota, aberta se o cursor está na chamada
        local notes = self.book:notesIn(self.first, self.last)
        local i = self.cursor
        local opts = { word = self:cursorWord(), notes = #notes > 0 and notes or nil, lang = self.reader:dictLanguage(),
            onLang = function(lang) self.reader:setDictLanguage(lang) end,
            onFound = function(res, lang) self.reader:addWord(res, lang, self.book.words[i], i) end }
        for k, n in ipairs(notes) do
            if n.at == self.cursor then opts.tab, opts.noteStart = "nota", k break end
        end
        self.app:push(require("lookup_screen").new(opts))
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
            elseif w.i == self.cursor then
                draw.color(t.surfaceActive)
                love.graphics.rectangle("fill", x - 4, y - 2, w.w + 8, self.font:getHeight() + 4, 4, 4)
                draw.color(t.accent)
            elseif w.i == self.reading then
                -- a palavra atual da leitura, quando o cursor saiu dela: sublinhado discreto
                draw.color(t.accent)
                love.graphics.rectangle("fill", x, y + self.font:getHeight() + 1, w.w, 2)
                draw.color(t.foreground)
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
    local hints = { { "A", "ler daqui" }, { "rs", "palavra" }, { "R3", "consultar" } }
    if #self.images > 0 then hints[#hints + 1] = { "Y", "imagem" } else hints[#hints + 1] = { "lr", "parágrafo" } end
    hints[#hints + 1] = { "B", "voltar" }
    draw.hints(hints, t)
    if self.toast and self.ctx.now() < self.toast.untilT then draw.toast(self.toast.text, t) end
end

return M
