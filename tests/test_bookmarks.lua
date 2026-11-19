-- Marcadores: a frase marcada, guardada por livro e exportada num texto legível.
local bookmarks = require("bookmarks")
local bookbuilder = require("bookbuilder")
local fsutil = require("fsutil")

local function tempDir()
    local p = os.tmpname()
    os.remove(p)
    assert(fsutil.mkdirp(p))
    return p
end

local function sentences()
    local b = bookbuilder.new()
    b:paragraph("Um dois. Três quatro. Cinco seis. Sete oito.")
    return b:build({ title = "T" })
end

local function info(title)
    return { title = title or "Livro", author = "Autora", label = function(i) return "p. " .. i end }
end

return {
    ["marcas: toggle marca o início da frase e desmarca a mesma frase"] = function()
        local book, list = sentences(), {}
        T.eq(bookmarks.toggle(list, book, 4, 100), true)
        T.eq(#list, 1); T.eq(list[1].index, 3); T.eq(list[1].text, "Três quatro."); T.eq(list[1].created, 100)
        T.eq(bookmarks.find(list, 3), 1)
        T.eq(bookmarks.toggle(list, book, 3, 200), false)
        T.eq(#list, 0)
    end,
    ["marcas: ficam na ordem do texto"] = function()
        local book, list = sentences(), {}
        bookmarks.toggle(list, book, 6, 1); bookmarks.toggle(list, book, 2, 2)
        T.eq(list[1].index, 1); T.eq(list[2].index, 5)
    end,
    ["marcas: texto da frase vai até 60 palavras"] = function()
        local b = bookbuilder.new()
        b:paragraph(string.rep("palavra ", 80) .. "fim.")
        local list = {}
        bookmarks.toggle(list, b:build({ title = "T" }), 10, 1)
        local words = 0
        for _ in list[1].text:gmatch("%S+") do words = words + 1 end
        T.eq(words, 60); T.eq(list[1].text:sub(-3), "…")
    end,
    ["marcas: gravar e ler de volta; o arquivo legível tem título, rótulo e frase"] = function()
        local dir, book, list = tempDir(), sentences(), {}
        bookmarks.toggle(list, book, 4, os.time({ year = 2026, month = 11, day = 19, hour = 21, min = 30 }))
        bookmarks.toggle(list, book, 7, 5)
        T.ok(bookmarks.save(dir, "k1", list, info()))
        local back = bookmarks.load(dir, "k1")
        T.eq(#back, 2); T.eq(back[1].index, 3); T.eq(back[1].text, "Três quatro."); T.eq(back[2].index, 7)
        local text = assert(fsutil.readAll(dir .. "/marcas/Livro.txt"))
        T.ok(text:find("Marcas — Livro (Autora)", 1, true), text)
        T.ok(text:find("p. 3 · 19/11/2026 21:30\nTrês quatro.", 1, true), text)
    end,
    ["marcas: título com barra vira nome de arquivo seguro; sem marcas, sem arquivo legível"] = function()
        local dir, book, list = tempDir(), sentences(), {}
        bookmarks.toggle(list, book, 1, 1)
        bookmarks.save(dir, "k2", list, info("A/B: C?"))
        T.ok(fsutil.exists(dir .. "/marcas/A B C.txt"))
        bookmarks.toggle(list, book, 1, 2)
        bookmarks.save(dir, "k2", list, info("A/B: C?"))
        T.ok(not fsutil.exists(dir .. "/marcas/A B C.txt"))
        T.eq(#bookmarks.load(dir, "k2"), 0)
    end,
    ["marcas: sem pasta de dados nada quebra"] = function()
        T.eq(#bookmarks.load(nil, "k"), 0)
        T.eq(#bookmarks.load(tempDir(), "inexistente"), 0)
    end,
}
