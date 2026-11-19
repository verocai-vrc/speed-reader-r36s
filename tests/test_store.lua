local fsutil = require("fsutil")
local store = require("store")
local library = require("library")
local bookbuilder = require("bookbuilder")
local book = require("book")

local function tempDir()
    local p = os.tmpname()
    os.remove(p)
    assert(fsutil.mkdirp(p))
    return p
end

local function writeFile(path, s)
    local f = assert(io.open(path, "wb"))
    f:write(s)
    f:close()
end

return {
    ["configuração: padrões da rodada 2"] = function()
        local d = require("store").DEFAULT_CONFIG
        T.eq(d.softStart, false); T.eq(d.chapterCard, true); T.eq(d.chapterPause, false)
        T.eq(d.resumeContext, true); T.eq(d.aButton, "alterna"); T.eq(d.longWords, "dividir")
        T.eq(d.readingTimerMin, 0); T.eq(d.nightTheme, ""); T.eq(d.nightStart, 21); T.eq(d.nightEnd, 7)
        T.eq(d.esCovers, true)
    end,
    ["cache v2: páginas e imagens de ida e volta; virtuais não são gravadas"] = function()
        local s = store.new(tempDir())
        local b = bookbuilder.new()
        b:paragraphParts({ { mark = "page", label = "1", source = "lista" }, "a b c" })
        b:paragraphParts({ { mark = "image", path = "OEBPS/f.png", caption = "Le\tgenda\n2", credit = "© X" }, "d" })
        local bk = b:build({ title = "T" })
        bk.pages = { { first = 1, label = "1", kind = "impressa" } }
        bk:numberImages()
        s:saveBook("k", bk)
        local back = assert(s:loadBook("k"))
        T.eq(back.pages[1].kind, "impressa"); T.eq(back.images[1].caption, "Le\tgenda\n2"); T.eq(back.images[1].n, 1)
        bk.pages = { { first = 1, label = "1", kind = "virtual" } }
        s:saveBook("v", bk)
        T.eq(#assert(s:loadBook("v")).pages, 0)
    end,
    ["cache v1: loadBook recusa, loadOldWords devolve as palavras"] = function()
        local d = tempDir()
        local s = store.new(d)
        writeFile(d .. "/cache/old.lrsvp", "LRSVP1 1\nT\nA\n3\n1\n0\num\ndois\ntrês\nFIM\n")
        T.eq(s:loadBook("old"), nil)
        T.eq(table.concat(s:loadOldWords("old"), "|"), "um|dois|três")
    end,
    ["shellQuote resiste a aspas e espaços"] = function()
        local q = fsutil.shellQuote("a'b c")
        T.eq(io.popen("printf %s " .. q):read("*a"), "a'b c")
        T.eq(io.popen("printf %s " .. fsutil.shellQuote("$(echo x) `y` \"z\"")):read("*a"), "$(echo x) `y` \"z\"")
    end,
    ["fsutil: mkdirp, exists, size, writeAtomic e list"] = function()
        local d = tempDir()
        T.ok(fsutil.mkdirp(d .. "/a b/c'd"))
        T.ok(fsutil.exists(d .. "/a b/c'd"))
        T.ok(fsutil.writeAtomic(d .. "/a b/f.txt", "olá"))
        T.eq(fsutil.readAll(d .. "/a b/f.txt"), "olá")
        T.eq(fsutil.size(d .. "/a b/f.txt"), 4)
        T.eq(fsutil.size(d .. "/nada"), nil)
        T.ok(not fsutil.exists(d .. "/a b/f.txt.tmp"))
        local names = fsutil.list(d .. "/a b")
        table.sort(names)
        T.eq(table.concat(names, "|"), "c'd|f.txt")
    end,
    ["config: padrões e ida e volta"] = function()
        local s = store.new(tempDir())
        local cfg = s:loadConfig()
        T.eq(cfg.wpm, 300)
        T.eq(cfg.anchor, 35)
        T.eq(cfg.focusHighlight, true)
        T.eq(cfg.theme, "grafite")
        T.eq(cfg.lastBook, nil)
        cfg.wpm, cfg.focusHighlight, cfg.lastBook = 450, false, "Meu = livro\nnovo.epub"
        T.ok(s:saveConfig(cfg))
        local again = s:loadConfig()
        T.eq(again.wpm, 450)
        T.eq(again.focusHighlight, false)
        T.eq(again.lastBook, "Meu = livro\nnovo.epub")
        T.eq(again.fontSize, 56)
    end,
    ["progresso: ida e volta, tmp órfão e arquivo corrompido"] = function()
        local dir = tempDir()
        local s = store.new(dir)
        local k = s:key("livros/Musashi.epub", 1980619)
        T.ok(k:match("^%x%x%x%x%x%x%x%x%-1980619$"), k)
        T.ok(s:key("a.epub", 1) ~= s:key("b.epub", 1))
        T.eq(s:loadProgress(k), nil)
        T.ok(s:saveProgress(k, { index = 1234, wpm = 350, lastRead = 1700000000, title = "Musashi", count = 614804 }))
        local p = s:loadProgress(k)
        T.eq(p.index, 1234)
        T.eq(p.wpm, 350)
        T.eq(p.title, "Musashi")
        T.eq(p.count, 614804)
        writeFile(dir .. "/progresso/" .. k .. ".txt.tmp", "index=99\n")
        T.eq(s:loadProgress(k).index, 1234)
        writeFile(dir .. "/progresso/" .. k .. ".txt", "lixo sem formato\0\255")
        T.eq(s:loadProgress(k), nil)
    end,
    ["cache de livro grande: ida e volta idêntica e rápida"] = function()
        local words, starts = {}, {}
        for i = 1, 300000 do
            words[i] = (i % 17 == 0) and "terminou." or ((i % 5 == 0) and "coração," or "palavra" .. (i % 97))
            if i % 120 == 1 then starts[#starts + 1] = i end
        end
        local original = book.wrap({ title = "Título\tcom\\escape", author = "Autor\nNovo", words = words,
            paraStarts = starts, chapters = { { title = "Um", first = 1 }, { title = "Dois: dó", first = 100001 },
                { title = "Três", first = 200001 } } })
        local s = store.new(tempDir())
        T.ok(s:saveBook("k1", original))
        local t0 = os.clock()
        local loaded = s:loadBook("k1")
        local dt = os.clock() - t0
        T.ok(dt < 1.5, ("loadBook levou %.2fs"):format(dt))
        T.eq(loaded.title, original.title)
        T.eq(loaded.author, original.author)
        T.eq(loaded:count(), 300000)
        T.eq(table.concat(loaded.words, " "), table.concat(words, " "))
        T.eq(table.concat(loaded.paraStarts, ","), table.concat(starts, ","))
        T.eq(#loaded.chapters, 3)
        T.eq(loaded.chapters[2].title, "Dois: dó")
        T.eq(loaded.chapters[3].first, 200001)
        T.eq(loaded:nextSentence(1), 18)
        T.eq(s:loadBook("nao-existe"), nil)
    end,
    ["cache com versão antiga ou truncado é descartado"] = function()
        local dir = tempDir()
        local s = store.new(dir)
        local b = bookbuilder.new()
        b:paragraph("Um dois três.")
        T.ok(s:saveBook("k", b:build({ title = "x" })))
        local path = dir .. "/cache/k.lrsvp"
        local data = fsutil.readAll(path)
        writeFile(path, data:sub(1, #data - 4))
        T.eq(s:loadBook("k"), nil)
        writeFile(path, (data:gsub("^LRSVP1 %d+", "LRSVP1 0")))
        T.eq(s:loadBook("k"), nil)
    end,
    ["biblioteca lista só formatos suportados, recentes primeiro"] = function()
        local dir = tempDir()
        local books = dir .. "/books"
        fsutil.mkdirp(books .. "/sub pasta")
        writeFile(books .. "/b.txt", "texto")
        writeFile(books .. "/a.epub", "x")
        writeFile(books .. "/x.pdf", "x")
        writeFile(books .. "/._a.epub", "lixo do macOS")
        writeFile(books .. "/sub pasta/C'est.RSVP", "@title C\nOi.")
        local s = store.new(dir .. "/dados")
        local items = library.scan(books, s)
        T.eq(#items, 3)
        T.eq(items[1].title, "a")
        T.eq(items[1].ext, "epub")
        T.eq(items[3].rel, "sub pasta/C'est.RSVP")
        local k = s:key("b.txt", fsutil.size(books .. "/b.txt"))
        s:saveProgress(k, { index = 50, wpm = 300, lastRead = os.time(), title = "Livro B", count = 100 })
        items = library.scan(books, s)
        T.eq(items[1].title, "Livro B")
        T.eq(items[1].progress, 0.5)
        T.ok(items[1].lastRead ~= nil)
        T.eq(items[1].key, k)
    end,
    ["biblioteca segue links simbólicos para livros"] = function()
        local dir = tempDir()
        local books, outside = dir .. "/books", dir .. "/fora"
        fsutil.mkdirp(books)
        fsutil.mkdirp(outside)
        writeFile(outside .. "/Livro Real.txt", "Oi.")
        os.execute("ln -s " .. fsutil.shellQuote(outside .. "/Livro Real.txt") .. " " .. fsutil.shellQuote(books .. "/Livro Real.txt"))
        local items = library.scan(books, store.new(dir .. "/dados"))
        T.eq(#items, 1)
        T.eq(items[1].rel, "Livro Real.txt")
        T.eq(fsutil.size(items[1].path), 3)
    end,
    ["livro aberto pelo ES tem a mesma chave que na biblioteca"] = function()
        local dir = tempDir()
        local books = dir .. "/books"
        fsutil.mkdirp(books)
        writeFile(books .. "/Meu Livro.txt", "Oi.")
        local s = store.new(dir .. "/dados")
        local fromList = library.scan(books, s)[1]
        for _, p in ipairs({ books .. "/Meu Livro.txt", books .. "//Meu Livro.txt", books .. "/./Meu Livro.txt" }) do
            local it = library.itemFor(p, books, s)
            T.eq(it.rel, "Meu Livro.txt", p)
            T.eq(it.key, fromList.key, p)
            T.eq(it.title, "Meu Livro")
        end
        local outside = library.itemFor(dir .. "/fora.txt", books, s)
        T.eq(outside.rel, dir .. "/fora.txt")
    end,
    ["padrões de leitura confortável, como o Nano"] = function()
        local d = store.DEFAULT_CONFIG
        T.eq(d.theme, "grafite")
        T.eq(d.font, "literata")
        T.eq(d.pauseMode, "frase")
        T.eq(d.phantomWords, true)
        T.eq(d.footer, "porcentagem")
        T.eq(d.showChapter, "pausado")
        T.eq(d.showProgress, "pausado")
        T.eq(d.showStatus, "sempre")
        T.eq(d.guides, "discretas")
    end,
}
