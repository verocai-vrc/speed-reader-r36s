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
