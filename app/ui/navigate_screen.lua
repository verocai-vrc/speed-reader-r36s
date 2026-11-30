-- Menu Navegar (Y): abas Capítulos · Marcas · Palavras · Imagens · Ir para. L1/R1 trocam de aba, ↑/↓ escolhem,
-- ←/→ pulam uma tela, A vai, B volta. Nas abas Marcas e Palavras, X apaga (A em Palavras reabre a consulta); no Ir
-- para, ↑/↓ mudam o dígito, ←/→ movem o cursor e X alterna entre página e porcentagem.
local draw = require("draw")
local jump = require("jump")
local paging = require("paging")

local M = {}
M.__index = M
M.TABS = { "capitulos", "marcas", "palavras", "imagens", "ir" }
M.LABELS = { "Capítulos", "Marcas", "Palavras", "Imagens", "Ir para" }
M.EMPTY = {
    capitulos = "Este livro não tem capítulos marcados.",
    marcas = "Nenhuma marca. Select marca a frase atual.",
    palavras = "Nenhuma palavra consultada. R3 consulta a palavra na tela.",
    imagens = "Este livro não tem imagens nem tabelas.",
}
M.ROW_H, M.Y0 = 44, 58
M.TOAST_MS = 1500
M.lastTab = nil -- última aba usada enquanto o app está aberto

local function tabIndex(tab)
    for k, t in ipairs(M.TABS) do if t == tab then return k end end
    return 1
end

function M.new(reader, tab)
    return setmetatable({ reader = reader, book = reader.book, tab = tab or M.lastTab or "capitulos" }, M)
end

function M:enter()
    self.visible = math.floor((draw.H - 44 - M.Y0) / M.ROW_H)
    self:open(self.tab)
end

function M:rows()
    if self.tab == "capitulos" then return self.book.chapters end
    if self.tab == "marcas" then return self.reader.marks or {} end
    if self.tab == "palavras" then return self.reader.vocab or {} end
    if self.tab == "imagens" then return self.book.images end
    return {}
end

-- Abre uma aba com a linha mais próxima da posição de leitura escolhida.
function M:open(tab)
    self.tab, M.lastTab = tab, tab
    local i = self.reader.session:index()
    local sel = 1
    if tab == "capitulos" then
        self.current = self.book:chapterOf(i)
        sel = self.current or 1
    elseif tab == "marcas" then
        for k, m in ipairs(self:rows()) do if m.index <= i then sel = k end end
    elseif tab == "imagens" then
        for k, im in ipairs(self:rows()) do if im.at <= i then sel = k end end
    else
        self.hasPages = jump.lastPage(self.book) ~= nil
        self.mode = self.hasPages and "pagina" or "porcentagem"
        self:resetDigits()
    end
    self.selected = sel
    self.top = draw.scrollTop(sel, math.max(1, sel - math.floor(self.visible / 2)), self.visible, #self:rows())
end

-- ===== Ir para =====

function M:resetDigits()
    local i = self.reader.session:index()
    local value, width
    if self.mode == "pagina" then
        width = #tostring(jump.lastPage(self.book))
        local k = self.book:pageOf(i)
        value = k and tonumber(self.book.pages[k].label) or 1
    else
        width = 3
        value = math.floor(self.reader.session:progress() * 100)
    end
    value = math.max(0, math.min(math.floor(value), 10 ^ width - 1))
    self.digits = {}
    for c in string.format("%0" .. width .. "d", value):gmatch("%d") do self.digits[#self.digits + 1] = tonumber(c) end
    self.cursor = #self.digits
end

function M:value()
    local v = 0
    for _, d in ipairs(self.digits) do v = v * 10 + d end
    return v
end

-- Palavra de destino do número escolhido, ou nil (página que não existe).
function M:target()
    local v = self:value()
    if self.mode == "pagina" then return jump.page(self.book, v) end
    return jump.percent(self.book, math.min(100, v))
end

function M:jumpButton(name)
    if name == "up" or name == "down" then
        local d = self.digits[self.cursor] + (name == "up" and 1 or -1)
        self.digits[self.cursor] = d % 10
        if self.mode == "porcentagem" and self:value() > 100 then self.digits = { 1, 0, 0 } end
    elseif name == "left" then self.cursor = math.max(1, self.cursor - 1)
    elseif name == "right" then self.cursor = math.min(#self.digits, self.cursor + 1)
    elseif name == "x" and self.hasPages then
        self.mode = self.mode == "pagina" and "porcentagem" or "pagina"
        self:resetDigits()
    elseif name == "a" then
        local i = self:target()
        if i then self:go(i) else self:showToast("Página " .. self:value() .. " não existe") end
    end
end

-- ===== ações =====

function M:showToast(text)
    self.toast = { text = text, untilT = self.ctx.now() + M.TOAST_MS }
end

function M:go(i)
    local n = math.max(1, self.book:count())
    self.reader.session:seek(math.max(1, math.min(i, n)))
    self.app:pop()
end

function M:move(delta)
    local n = #self:rows()
    if n == 0 then return end
    self.selected = math.max(1, math.min(n, self.selected + delta))
    self.top = draw.scrollTop(self.selected, self.top, self.visible, n)
end

function M:act(item)
    if self.tab == "capitulos" then self:go(item.first)
    elseif self.tab == "marcas" then self:go(item.index)
    elseif self.tab == "palavras" then
        -- reabre a consulta no idioma da palavra, sem contar de novo
        self.app:push(require("lookup_screen").new({ word = item.head, lang = item.lang, tab = item.lang }))
    elseif self.tab == "imagens" then
        self.app:push(require("image_screen").new({ images = self.book.images, total = #self.book.images,
            start = self.selected, gallery = true, bookPath = self.reader.item.path,
            onJump = function(at) self:go(at) end }))
    end
end

function M:deleteMark()
    local marks = self.reader.marks
    if not marks[self.selected] then return end
    table.remove(marks, self.selected)
    if self.reader.saveMarks then self.reader:saveMarks() end
    self.selected = math.max(1, math.min(self.selected, #marks))
    self.top = draw.scrollTop(self.selected, self.top, self.visible, #marks)
    self:showToast("Marca apagada")
end

function M:deleteWord()
    local list = self.reader.vocab
    if not list[self.selected] then return end
    require("vocab").remove(list, self.selected)
    if self.reader.saveVocab then self.reader:saveVocab() end
    self.selected = math.max(1, math.min(self.selected, #list))
    self.top = draw.scrollTop(self.selected, self.top, self.visible, #list)
    self:showToast("Palavra apagada")
end

function M:button(name)
    if name == "l1" or name == "r1" then
        local k = (tabIndex(self.tab) + (name == "r1" and 1 or -1) - 1) % #M.TABS + 1
        self:open(M.TABS[k])
    elseif name == "b" then self.app:pop()
    elseif self.tab == "ir" then self:jumpButton(name)
    elseif name == "up" then self:move(-1)
    elseif name == "down" then self:move(1)
    elseif name == "left" then self:move(-self.visible)
    elseif name == "right" then self:move(self.visible)
    elseif name == "a" then
        local item = self:rows()[self.selected]
        if item then self:act(item) end
    elseif name == "x" and self.tab == "marcas" then self:deleteMark()
    elseif name == "x" and self.tab == "palavras" then self:deleteWord()
    end
end

-- ===== desenho =====

-- "p. 89" (ou "~p. 12") da palavra i; sem páginas, a porcentagem.
function M.place(book, i, printedOnly)
    local k = book:pageOf(i)
    local page = k and book.pages[k]
    if page and not (printedOnly and page.kind == "virtual") then return paging.label(page) end
    if printedOnly then return nil end
    return math.floor((i - 1) / math.max(1, book:count()) * 100) .. "%"
end

function M:chapterTime(c)
    local chapters = self.book.chapters
    local last = chapters[c + 1] and (chapters[c + 1].first - 1) or self.book:count()
    local ms = math.max(0, last - chapters[c].first + 1) * math.floor(60000 / self.ctx.cfg.wpm)
    return require("reader_screen").minutesText(ms)
end

function M:drawRows(t)
    local f, small = draw.font(self.ctx.cfg.font, 20), draw.ui(16)
    local book = self.book
    local function right(text, x, y, w, h)
        local rw = small:getWidth(text)
        draw.print(small, text, x + w - rw, y + (h - small:getHeight()) / 2, t.subtle)
        return rw
    end
    local render
    if self.tab == "capitulos" then
        render = function(ch, x, y, w, h, selected)
            local c = self.chapterIndex[ch]
            local info = self:chapterTime(c)
            local place = M.place(book, ch.first, true)
            if place then info = place .. " · " .. info end
            local rw = right(info, x, y, w, h)
            if c == self.current then
                draw.color(t.accent)
                love.graphics.circle("fill", x + 7, y + h / 2, 5)
            end
            local color = t.foreground
            if c == self.current then color = t.accent elseif self.current and c < self.current and not selected then color = t.subtle end
            draw.text(f, ch.title, x + 22, y + (h - f:getHeight()) / 2, w - rw - 36, "left", color)
        end
        if not self.chapterIndex then
            self.chapterIndex = {}
            for k, ch in ipairs(book.chapters) do self.chapterIndex[ch] = k end
        end
    elseif self.tab == "marcas" then
        render = function(m, x, y, w, h)
            local rw = right(M.place(book, m.index) .. " · " .. os.date("%d/%m", m.created or 0), x, y, w, h)
            draw.text(f, m.text or "", x + 4, y + (h - f:getHeight()) / 2, w - rw - 20, "left", t.foreground)
        end
    elseif self.tab == "palavras" then
        render = function(item, x, y, w, h)
            local rw = right(M.place(book, item.index or 1) .. " · " .. os.date("%d/%m", item.time or 0), x, y, w, h)
            local text = item.head
            if item.word and require("dictionary").normalize(item.word) ~= item.head then
                text = text .. " (" .. item.word .. ")"
            end
            draw.text(f, text, x + 4, y + (h - f:getHeight()) / 2, w - rw - 20, "left", t.foreground)
        end
    else
        render = function(im, x, y, w, h)
            local rw = right(M.place(book, math.min(im.at, math.max(1, book:count()))), x, y, w, h)
            local name = (im.kind == "table" and "Tabela " or "Imagem ") .. (im.n or "")
            local text = (im.caption or "") ~= "" and ((im.n or "") .. " · " .. im.caption) or name
            draw.text(f, text, x + 4, y + (h - f:getHeight()) / 2, w - rw - 20, "left", t.foreground)
        end
    end
    draw.list(self:rows(), self.selected, self.top, M.Y0, M.ROW_H, self.visible, t, render)
end

function M:drawJump(t)
    local cfg = self.ctx.cfg
    local label = draw.ui(20)
    draw.text(label, self.mode == "pagina" and "Página" or "Porcentagem", draw.MARGIN, 96, draw.W - 2 * draw.MARGIN,
        "center", t.muted)
    local big = draw.font(cfg.font, 72)
    local cw = big:getWidth("0") + 14
    local suffix = self.mode == "pagina" and (" de " .. jump.lastPage(self.book)) or "%"
    local sw = label:getWidth(suffix)
    local x = math.floor((draw.W - (#self.digits * cw + 10 + sw)) / 2)
    local y = 150
    for k, d in ipairs(self.digits) do
        local dx = x + (k - 1) * cw
        if k == self.cursor then
            draw.color(t.surfaceActive)
            love.graphics.rectangle("fill", dx, y - 4, cw - 6, big:getHeight() + 8, 6, 6)
            draw.triangle(dx + (cw - 6) / 2, y - 18, 8, "up", t.accent)
            draw.triangle(dx + (cw - 6) / 2, y + big:getHeight() + 18, 8, "down", t.accent)
        end
        draw.print(big, tostring(d), dx + (cw - 6 - big:getWidth(tostring(d))) / 2, y,
            k == self.cursor and t.accent or t.foreground)
    end
    draw.print(label, suffix, x + #self.digits * cw + 10, y + big:getHeight() - label:getHeight() - 10, t.subtle)
    local i = self:target()
    local dest = "Página não encontrada"
    if i then
        local c = self.book:chapterOf(i)
        dest = c and self.book.chapters[c].title or table.concat(self.book.words, " ", i, math.min(self.book:count(), i + 8))
    end
    draw.text(draw.font(cfg.font, 20), dest, draw.MARGIN, y + big:getHeight() + 48, draw.W - 2 * draw.MARGIN, "center",
        t.subtle)
end

function M:draw()
    local t = self.ctx.theme()
    love.graphics.clear(t.background)
    local rows = self:rows()
    draw.tabs(M.LABELS, tabIndex(self.tab), t, (self.tab ~= "ir" and #rows > 0) and (self.selected .. "/" .. #rows) or nil)
    local hints
    if self.tab == "ir" then
        self:drawJump(t)
        hints = { { "A", "ir" }, { "ud", "dígito" }, { "lr", "mover" } }
        if self.hasPages then hints[#hints + 1] = { "X", self.mode == "pagina" and "porcentagem" or "página" } end
    elseif #rows == 0 then
        draw.text(draw.ui(18), M.EMPTY[self.tab], draw.MARGIN, 200, draw.W - 2 * draw.MARGIN, "center", t.subtle)
        hints = {}
    else
        self:drawRows(t)
        hints = { { "A", (self.tab == "imagens" and "ver") or (self.tab == "palavras" and "consultar") or "ir" } }
        if self.tab == "marcas" or self.tab == "palavras" then hints[#hints + 1] = { "X", "apagar" } end
    end
    hints[#hints + 1] = { "L1/R1", "aba" }
    hints[#hints + 1] = { "B", "voltar" }
    draw.hints(hints, t)
    if self.toast and self.ctx.now() < self.toast.untilT then draw.toast(self.toast.text, t) end
end

return M
