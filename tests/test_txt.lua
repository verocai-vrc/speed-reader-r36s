local txt = require("formats.txt")

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

return {
    ["CP1252 vira UTF-8"] = function()
        local book = txt.parse(readFile("tests/fixtures/cp1252.txt"), "cp1252.txt")
        T.eq(book.title, "cp1252")
        T.eq(table.concat(book.words, " "), "O coração de “Lisboa” sempre… Fim.") -- "–" solto não tem texto legível e o Nano o descarta
        T.ok(true)
    end,
    ["BOM removido e parágrafos por linha em branco"] = function()
        local book = txt.parse(readFile("tests/fixtures/utf8-bom.txt"), "Meu Livro.TXT")
        T.eq(book.title, "Meu Livro")
        T.eq(book.words[1], "Primeira")
        T.eq(table.concat(book.paraStarts, ","), "1,8")
    end,
    ["capítulos em português e inglês"] = function()
        local book = txt.parse(readFile("tests/fixtures/capitulos.txt"), "capitulos.txt")
        T.eq(#book.chapters, 2)
        T.eq(book.chapters[1].title, "Capítulo 1")
        T.eq(book.words[book.chapters[1].first], "Capítulo")
        T.eq(book.chapters[2].title, "CAPÍTULO 2: O retorno")
        T.eq(book.words[book.chapters[2].first], "CAPÍTULO")
        local en = txt.parse("Chapter One\nHello.\n\n# Part Two\nBye.\nBookkeeping is not a chapter.\n", "en.txt")
        T.eq(#en.chapters, 2)
        T.eq(en.chapters[2].title, "Part Two")
    end,
    ["TXT vazio"] = function()
        T.eq(txt.parse("", "vazio.txt"):count(), 0)
        T.eq(txt.parse("\r\n \n", "vazio.txt"):count(), 0)
    end,
}
