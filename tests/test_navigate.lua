-- Menu Navegar (Y): capítulos, marcas, imagens e ir para; e os saltos por página e porcentagem.
package.path = "app/ui/?.lua;" .. package.path
local fakeFont = {
    getWidth = function(_, s) return #s * 10 end, getHeight = function() return 20 end,
    setFallbacks = function() end, getWrap = function(_, s) return 0, { s } end,
}
_G.love = _G.love or {
    graphics = { newFont = function() return fakeFont end },
    filesystem = { getInfo = function() return nil end },
}
local jump = require("jump")
local bookbuilder = require("bookbuilder")
local session = require("session")
local store = require("store")

local function sentences()
    local b = bookbuilder.new()
    b:paragraph("Um dois. Três quatro. Cinco seis. Sete oito.")
    return b:build({ title = "T" })
end

local function withPages(labels)
    local book = sentences()
    book.pages = {}
    for k, l in ipairs(labels) do book.pages[k] = { first = k * 2 - 1, label = l, kind = "impressa" } end
    return book
end

-- Leitor falso com sessão de verdade; anota as telas empurradas e quantas foram fechadas.
local function reader_of(s) return s.reader end

local function navigate(book, tab)
    local cfg = {}
    for k, v in pairs(store.DEFAULT_CONFIG) do cfg[k] = v end
    local reader = { book = book, session = session.new(book, cfg, 1), marks = {}, vocab = {}, item = { path = "x.epub" } }
    local pushed, popped = {}, { n = 0 }
    local Navigate = require("navigate_screen")
    Navigate.lastTab = nil -- cada teste começa como um app recém-aberto
    local s = Navigate.new(reader, tab)
    s.ctx = { cfg = cfg, now = function() return 0 end, theme = function() return {} end, store = {} }
    s.app = { push = function(_, scr) pushed[#pushed + 1] = scr end, pop = function() popped.n = popped.n + 1 end }
    s:enter()
    return s, reader, pushed, popped
end

return {
    ["ir para: página com o rótulo, ou a seguinte numérica; sem páginas, nil"] = function()
        local book = withPages({ "i", "1", "2", "5" }) -- começam em 1, 3, 5, 7
        T.eq(jump.page(book, 2), 5)
        T.eq(jump.page(book, 3), 7)
        T.eq(jump.page(book, 9), nil)
        T.eq(jump.page(sentences(), 1), nil)
    end,
    ["ir para: porcentagem cai no início da frase"] = function()
        local book = sentences()
        T.eq(jump.percent(book, 50), 3)
        T.eq(jump.percent(book, 0), 1)
        T.eq(jump.percent(book, 100), 7)
    end,
    ["navegar: livro sem capítulos, marcas nem imagens abre e troca de aba"] = function()
        local s = navigate(sentences())
        T.eq(s.tab, "capitulos")
        for _ = 1, #require("navigate_screen").TABS do
            for _, b in ipairs({ "up", "down", "left", "right", "a", "x" }) do s:button(b) end
            s:button("r1")
        end
        s:button("l1"); T.eq(s.tab, "ir")
        T.eq(require("navigate_screen").new(reader_of(s)).tab, "ir") -- reabre na última aba usada
    end,
    ["navegar: Ir para sem páginas começa em Porcentagem; A vai e fecha"] = function()
        local s, reader, _, popped = navigate(sentences(), "ir")
        T.eq(s.mode, "porcentagem")
        s.digits = { 0, 5, 0 }
        s:button("a")
        T.eq(reader.session:index(), 3); T.eq(popped.n, 1)
        T.eq(navigate(withPages({ "1", "2" }), "ir").mode, "pagina")
    end,
    ["navegar: capítulo escolhido com A leva até ele"] = function()
        local b = bookbuilder.new()
        b:chapter("Um"); b:paragraph("a b c")
        b:chapter("Dois"); b:paragraph("d e f")
        local s, reader, _, popped = navigate(b:build({ title = "T" }))
        s:button("down"); s:button("a")
        T.eq(reader.session:index(), 4); T.eq(popped.n, 1)
    end,
    ["navegar: aba Palavras abre a consulta com A e apaga com X"] = function()
        local book = sentences()
        local s, reader, pushed = navigate(book, "palavras")
        T.eq(s.tab, "palavras"); T.eq(#s:rows(), 0)
        local saved = 0
        reader.saveVocab = function() saved = saved + 1 end
        local vocab = require("vocab")
        vocab.add(reader.vocab, { head = "correr", word = "correram", lang = "pt", index = 3, time = 100 })
        vocab.add(reader.vocab, { head = "run", word = "ran", lang = "en", index = 5, time = 200 })
        s:enter()
        T.eq(#s:rows(), 2)
        s:button("a")
        local o = pushed[1].opts
        T.eq(o.word, "run"); T.eq(o.lang, "en"); T.eq(o.tab, "en"); T.eq(o.onFound, nil)
        s:button("down"); s:button("x")
        T.eq(#reader.vocab, 1); T.eq(reader.vocab[1].head, "run"); T.eq(saved, 1); T.eq(s.toast.text, "Palavra apagada")
        local labels = table.concat(require("navigate_screen").LABELS, ",")
        T.eq(labels, "Capítulos,Marcas,Palavras,Imagens,Ir para")
    end,
    ["navegar: X apaga a marca escolhida"] = function()
        local book = sentences()
        local s, reader = navigate(book, "marcas")
        require("bookmarks").toggle(reader.marks, book, 3, 1)
        s:enter()
        s:button("x")
        T.eq(#reader.marks, 0); T.eq(s.toast.text, "Marca apagada")
    end,
    ["navegar: imagem abre a galeria e X vai até o ponto do texto"] = function()
        local book = sentences()
        book.images = { { at = 3, path = "a.png", caption = "", credit = "" }, { at = 6, path = "b.png", caption = "Mapa", credit = "" } }
        book:numberImages()
        local s, reader, pushed, popped = navigate(book, "imagens")
        s:button("down"); s:button("a")
        local g = pushed[1]
        T.eq(g.opts.start, 2); T.ok(g.opts.gallery)
        g.opts.onJump(6)
        T.eq(reader.session:index(), 6); T.eq(popped.n, 1)
    end,
}
