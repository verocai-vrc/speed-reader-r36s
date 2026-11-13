local rsvpfile = require("formats.rsvpfile")

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

return {
    ["diretivas de título e capítulo"] = function()
        local book = rsvpfile.parse(readFile("tests/fixtures/rsvp/basic-markdown-expected.rsvp"), "x.rsvp")
        T.eq(book.title, "Basic Markdown Extension Vector")
        T.eq(book.chapters[1].title, "Chapter Markdown Extension")
        T.eq(book.chapters[1].first, 1)
        T.eq(table.concat(book.words, " "), "This checks the long markdown extension.")
    end,
    ["@para cria parágrafos e linhas seguidas continuam o parágrafo"] = function()
        local book = rsvpfile.parse(readFile("tests/fixtures/rsvp/sample-expected.rsvp"), "sample.rsvp")
        T.eq(book.title, "Letter")
        T.eq(book.words[1], "Your")
        T.eq(book.paraStarts[2], 3)
        local last = book.paraStarts[#book.paraStarts]
        T.eq(book:paragraphText(#book.paraStarts), "Your Name")
        T.ok(last > 100)
    end,
    ["@@ escapa uma linha que começa com @"] = function()
        local book = rsvpfile.parse(readFile("tests/fixtures/rsvp/basic-text-expected.rsvp"), "b.rsvp")
        T.eq(book.words[#book.words - 3], "@directive-looking")
        T.eq(#book.chapters, 2)
    end,
    ["sem @title usa o nome do arquivo; @author lido"] = function()
        local book = rsvpfile.parse("@rsvp 1\n@author: Fulano\n\nTexto aqui.\n", "Meu livro.rsvp")
        T.eq(book.title, "Meu livro")
        T.eq(book.author, "Fulano")
        T.eq(book:count(), 2)
    end,
}
