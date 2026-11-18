-- Telas sem o LÖVE: um "love" mínimo mede texto com 10 px por byte.
package.path = "app/ui/?.lua;" .. package.path
local fakeFont = {
    getWidth = function(_, s) return #s * 10 end, getHeight = function() return 20 end,
    setFallbacks = function() end, getWrap = function(_, s) return 0, { s } end,
}
_G.love = _G.love or {
    graphics = { newFont = function() return fakeFont end },
    filesystem = { getInfo = function() return nil end },
}
local bookbuilder = require("bookbuilder")
local session = require("session")
local store = require("store")

local function reader()
    local b = bookbuilder.new()
    b:paragraph("Primeira frase aqui. Segunda frase também.")
    b:paragraph("Outro parágrafo com palavras.")
    local book = b:build({ title = "T" })
    local cfg = {}
    for k, v in pairs(store.DEFAULT_CONFIG) do cfg[k] = v end
    return { book = book, session = session.new(book, cfg, 4) }, cfg
end

return {
    ["imagem: ajuste, centro e contador"] = function()
        local Img = require("image_screen")
        T.eq(Img.fitScale(1000, 500, 600, 300), 0.6)
        T.eq(Img.fitScale(100, 100, 600, 400), 2)
        local cx, cy = Img.clampCenter(0, 0, 1000, 500, 0.6, 600, 300); T.eq(cx, 500); T.eq(cy, 250)
        cx = Img.clampCenter(0, 250, 1000, 500, 1.2, 600, 300); T.eq(cx, 250) -- 600/1.2/2
        T.eq(Img.counter(2, 71), "2 de 71")
    end,
    ["imagem: galeria passa com A, libera a anterior e termina uma vez"] = function()
        local released, done = 0, {}
        local fake = function() return { getWidth = function() return 640 end, getHeight = function() return 400 end,
            release = function() released = released + 1 end } end
        local s = require("image_screen").new({ images = { { n = 1 }, { n = 2 }, { n = 3 } }, total = 3, bookPath = "x",
            load = fake, onDone = function(r) done[#done + 1] = r end })
        s.app = { pop = function() end }; s.ctx = { cfg = {}, held = function() return false end, theme = function() return {} end }
        s:enter(); s:button("a"); s:button("a"); T.eq(released, 2)
        s:button("a"); T.eq(table.concat(done, ","), "fim")
    end,
    ["imagem: B pula e erro de carga não trava"] = function() -- Review Focus 1
        local done
        local s = require("image_screen").new({ images = { { n = 1, caption = "Legenda" } }, total = 1, bookPath = "x",
            load = function() return nil, "Não consigo mostrar esta imagem" end, onDone = function(r) done = r end })
        s.app = { pop = function() end }; s.ctx = { cfg = {}, held = function() return false end }
        s:enter(); T.eq(s.err, "Não consigo mostrar esta imagem")
        s:button("b"); T.eq(done, "pular")
    end,
    ["página: A volta a ler a partir da palavra marcada"] = function()
        local r, cfg = reader()
        local Page = require("page_screen")
        local s = Page.new(r)
        local popped = false
        s.app = { pop = function() popped = true end }
        s.ctx = { cfg = cfg, now = function() return 5000 end }
        s:enter()
        s:button("a")
        T.ok(popped)
        T.eq(r.session:index(), 4)
        T.ok(r.session:playing(), "devia voltar a ler")
    end,
    ["página: A em outro parágrafo lê do início dele"] = function()
        local r, cfg = reader()
        local s = require("page_screen").new(r)
        s.app = { pop = function() end }
        s.ctx = { cfg = cfg, now = function() return 5000 end }
        s:enter()
        s:button("right")
        s:button("a")
        T.eq(r.session:index(), r.book.paraStarts[2])
        T.ok(r.session:playing())
    end,
    ["leitura: a dica do B diz voltar, ou sair quando aberto direto pelo ES"] = function()
        local Reader = require("reader_screen")
        T.eq(Reader.backLabel({ direct = false }), "voltar")
        T.eq(Reader.backLabel({ direct = true }), "sair")
    end,
    ["carregando: B cancela a preparação do livro"] = function()
        local Loading = require("loading_screen")
        local s = Loading.new({ path = "x.txt", rel = "x.txt", key = "k", title = "X" })
        local popped = false
        s.app = { pop = function() popped = true end }
        s.co = coroutine.create(function() end)
        s:button("b")
        T.ok(popped, "devia voltar")
        T.eq(s.co, nil)
    end,
}
