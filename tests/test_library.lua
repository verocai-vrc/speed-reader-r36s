-- Biblioteca: seções, campos novos do progresso, capas e tela de detalhes.
package.path = "app/ui/?.lua;" .. package.path
local library = require("library")
local store = require("store")
local fsutil = require("fsutil")
local zip = require("zip")
local covers = require("covers")

local function tempDir()
    local p = os.tmpname()
    os.remove(p)
    assert(fsutil.mkdirp(p))
    return p
end

local function item(rel, o)
    o = o or {}
    return { rel = rel, key = rel, title = o.title or rel, progress = o.progress, lastRead = o.lastRead,
        finished = o.finished or false, author = "" }
end

local function shape(rows)
    local got = {}
    for _, r in ipairs(rows) do
        got[#got + 1] = r.header and ("#" .. r.header) or ((r.continue and ">" or "") .. r.item.rel)
    end
    return table.concat(got, " ")
end

return {
    ["biblioteca: seções Lendo, Novos e Terminados, com Continuar no topo"] = function()
        local rows = library.sections({
            item("a", { title = "Ana", progress = 0.5, lastRead = 30 }),
            item("b", { title = "Bia" }),
            item("c", { title = "Caio", progress = 1, lastRead = 20, finished = true }),
            item("d", { title = "Duda", progress = 0.2, lastRead = 10 }),
            item("e", { title = "Alfa" }),
            item("f", { title = "Fim", finished = true, lastRead = 40 }),
        }, "d")
        T.eq(shape(rows), ">d #Lendo a d #Novos e b #Terminados f c")
    end,
    ["biblioteca: seção vazia some; terminado não vira Continuar"] = function()
        T.eq(shape(library.sections({ item("x") }, "x")), "#Novos x")
        T.eq(shape(library.sections({ item("c", { progress = 1, finished = true, lastRead = 1 }) }, "c")), "#Terminados c")
    end,
    ["biblioteca: progresso antigo sem os campos novos não quebra"] = function()
        local root = tempDir()
        local books = root .. "/books"
        fsutil.mkdirp(books)
        assert(fsutil.writeAtomic(books .. "/x.txt", "Olá mundo."))
        local s = store.new(root .. "/dados")
        local key = s:key("x.txt", fsutil.size(books .. "/x.txt"))
        s:saveProgress(key, { index = 5, count = 10, title = "X", lastRead = 7 })
        local it = library.scan(books, s)[1]
        T.eq(it.progress, 0.5); T.eq(it.author, ""); T.eq(it.finished, false); T.eq(it.remainingMs, nil)
        s:saveProgress(key, { index = 10, count = 10, title = "X" })
        T.eq(library.scan(books, s)[1].finished, true) -- chegou ao fim
        s:saveProgress(key, { index = 10, count = 10, title = "X", author = "Ana", remainingMs = 0, finished = false,
            chapters = 3, pagesLabel = "~12", pageLabel = "~4", images = 2 })
        it = library.scan(books, s)[1]
        T.eq(it.author, "Ana"); T.eq(it.finished, false); T.eq(it.remainingMs, 0)
        T.eq(it.chapters, 3); T.eq(it.pagesLabel, "~12"); T.eq(it.images, 2); T.eq(it.words, 10)
        T.eq(it.pageLabel, "~4") -- biblioteca: lê pageLabel do progresso
    end,
    ["capas: meta cover, cover-image e a primeira imagem do primeiro documento"] = function()
        local function href(f)
            local a = assert(zip.open(f))
            local h = covers.coverHref(a)
            a:close()
            return h
        end
        T.eq(href("tests/fixtures/calibre.epub"), "OEBPS/Images/capa.png")
        T.eq(href("tests/fixtures/paginas3.epub"), "EPUB/img/cover.png")
        T.eq(href("tests/fixtures/mini.epub"), "OEBPS/capa.jpg")
    end,
    ["capas: arquivo, marca de falha e quem ainda falta"] = function()
        local d = tempDir()
        T.eq(covers.file(d, "k"), d .. "/capas/k.png")
        local it = { key = "k", ext = "epub" }
        T.ok(covers.missing(it, d))
        covers.markFailed(it, d)
        T.ok(not covers.missing(it, d))
        T.ok(not covers.missing({ key = "t", ext = "txt" }, d))
    end,
    ["detalhes: marcar como lido grava o progresso e troca a ação"] = function()
        local saved
        local it = { key = "k", rel = "x.epub", path = "x.epub", ext = "epub", title = "X", progress = 0.5, finished = false }
        local s = require("details_screen").new(it)
        s.ctx = { store = { loadProgress = function() return { index = 5, count = 10 } end,
            saveProgress = function(_, _, p) saved = p end }, now = function() return 0 end, cfg = {} }
        s.app = { push = function() end, pop = function() end }
        s:enter()
        T.eq(#s.actions, 3); T.eq(s.actions[3].label, "Marcar como lido")
        s:button("down"); s:button("down"); s:button("a")
        T.eq(saved.finished, true); T.eq(saved.index, 5); T.ok(it.finished)
        T.eq(s.actions[3].label, "Marcar como não lido")
    end,
    ["detalhes: livro nunca aberto oferece Ler e Marcar como lido"] = function()
        local it = { key = "k", rel = "x.txt", path = "x.txt", ext = "txt", title = "X", finished = false }
        local s = require("details_screen").new(it)
        s.ctx = { store = { loadProgress = function() return nil end }, now = function() return 0 end, cfg = {} }
        s.app = { push = function() end, pop = function() end }
        s:enter()
        T.eq(#s.actions, 2); T.eq(s.actions[1].label, "Ler"); T.eq(s.actions[2].label, "Marcar como lido")
    end,
    ["biblioteca: resumo da sessão aparece ao voltar; um botão só fecha o cartão; Y abre estatísticas"] = function()
        local root = tempDir()
        fsutil.mkdirp(root .. "/books")
        local pushed = {}
        local s = require("library_screen").new()
        local ctx = { paths = { books = root .. "/books" }, store = store.new(root .. "/dados"), cfg = {},
            now = function() return 1000 end, sessionSummary = "Nesta leitura: 2 min" }
        s.ctx = ctx
        s.app = { push = function(_, scr) pushed[#pushed + 1] = scr end, quit = function() end }
        s:enter()
        s:resume()
        T.eq(s.summary.text, "Nesta leitura: 2 min"); T.eq(ctx.sessionSummary, nil)
        s:button("y")
        T.eq(s.summary, nil); T.eq(#pushed, 0)
        s:button("y")
        T.ok(pushed[1] and pushed[1].isStats)
    end,
}
