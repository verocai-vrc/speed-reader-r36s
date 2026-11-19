-- Marcas invisíveis de itálico e nota: saem antes de a palavra existir e viram dados do livro.
local marks = require("marks")
local bookbuilder = require("bookbuilder")

local O, C = marks.EM_OPEN, marks.EM_CLOSE

local function build(...)
    local b = bookbuilder.new()
    for _, p in ipairs({ ... }) do b:paragraph(p) end
    return b:build({ title = "t" })
end

local function italicWords(book)
    local t = {}
    for i, w in ipairs(book.words) do if book:isItalic(i) then t[#t + 1] = w end end
    return table.concat(t, " ")
end

return {
    ["marcas: códigos de uso privado e limpeza"] = function()
        T.eq(O, "\238\128\128"); T.eq(C, "\238\128\129")
        T.eq(marks.note(12), "\238\128\13012\238\128\131")
        T.eq(marks.strip("a" .. O .. "b" .. C .. " c" .. marks.note(3)), "ab c")
        T.ok(marks.has("x" .. O)); T.ok(not marks.has("xícara"))
    end,
    ["itálico: só a palavra marcada, e as palavras não mudam"] = function()
        local book = build("uma " .. O .. "palavra" .. C .. " só")
        T.eq(table.concat(book.words, " "), "uma palavra só")
        T.eq(italicWords(book), "palavra")
    end,
    ["itálico: trecho de várias palavras vira uma faixa"] = function()
        local book = build("Ele leu " .. O .. "Os Lusíadas inteiro" .. C .. " ontem.")
        T.eq(italicWords(book), "Os Lusíadas inteiro")
        T.eq(#book.italic, 1)
        T.eq(book.italic[1].first, 3); T.eq(book.italic[1].last, 5)
    end,
    ["itálico: marca no meio da palavra deixa a palavra itálica"] = function()
        local book = build("o x" .. O .. "y" .. C .. "z fim")
        T.eq(table.concat(book.words, " "), "o xyz fim")
        T.eq(italicWords(book), "xyz")
    end,
    ["itálico: atravessa as partes de um parágrafo com imagem"] = function()
        local b = bookbuilder.new()
        b:paragraphParts({ "a " .. O .. "b", { mark = "image", src = "x.png" }, "c" .. C .. " d" })
        local book = b:build({ title = "t" })
        T.eq(italicWords(book), "b c")
    end,
    ["marcas não mudam a divisão em palavras (hífen, travessão, reticências)"] = function()
        for _, text in ipairs({
            "inter-" .. O .. "nacional" .. C .. " fim",
            "x—" .. O .. "y" .. C .. " z",
            O .. "—" .. C .. " a",
            "fim " .. O .. "..." .. C .. " depois",
            "a " .. marks.note(2) .. " b",
            marks.note(1) .. " começo",
            "fim." .. marks.note(3) .. ",",
        }) do
            local book = build(text)
            local got = table.concat(book.words, "|")
            T.ok(not got:find("\238\128", 1, true), "marca vazou: " .. got)
            local want = {}
            for _, w in ipairs(build(marks.strip(text)).words) do want[#want + 1] = w end
            T.eq(got, table.concat(want, "|"), "texto: " .. marks.strip(text))
        end
    end,
    ["nota grudada fica na palavra; nota sozinha, na anterior; no começo, na seguinte"] = function()
        local book = build("Era humana”." .. marks.note(1) .. " Depois " .. marks.note(2) .. " veio.",
            marks.note(3) .. " Começo.")
        T.eq(table.concat(book.words, " "), "Era humana”. Depois veio. Começo.")
        T.eq(#book.noteRefs, 3)
        T.eq(book.noteRefs[1].at, 2); T.eq(book.noteRefs[1].id, 1)
        T.eq(book.noteRefs[2].at, 3); T.eq(book.noteRefs[2].id, 2)
        T.eq(book.noteRefs[3].at, 5); T.eq(book.noteRefs[3].id, 3)
    end,
    ["dropWords mantém itálico e notas nas palavras certas"] = function()
        local b = bookbuilder.new()
        b:paragraph("a 12 " .. O .. "b" .. C .. " c" .. marks.note(7) .. " d")
        b:dropWords({ 2 })
        local book = b:build({ title = "t" })
        T.eq(table.concat(book.words, " "), "a b c d")
        T.eq(italicWords(book), "b")
        T.eq(book.noteRefs[1].at, 3)
    end,
    ["notesIn: notas entre duas posições"] = function()
        local book = build("a b c d e")
        book.notes = { { at = 2, label = "1", text = "um" }, { at = 4, label = "2", text = "dois" } }
        T.eq(#book:notesIn(1, 3), 1)
        T.eq(book:notesIn(2, 4)[2].label, "2")
        T.eq(#book:notesIn(5, 5), 0)
    end,
}
