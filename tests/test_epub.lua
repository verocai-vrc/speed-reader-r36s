local zip = require("zip")
local epub = require("formats.epub")
local xhtml = require("formats.xhtml")
local loader = require("loader")

local DRM_MSG = "Este livro tem DRM e não pode ser aberto."

local function parse(path)
    local a = assert(zip.open(path))
    local book, err = epub.parse(a, path)
    a:close()
    return book, err
end

local function chapterTitles(book)
    local t = {}
    for _, c in ipairs(book.chapters) do t[#t + 1] = c.title end
    return table.concat(t, "|")
end

local function desktop(name)
    local p = os.getenv("HOME") .. "/Desktop/" .. name
    local f = io.open(p, "rb")
    if f then f:close() return p end
end

return {
    ["xhtml: blocos, títulos, entidades e tags ignoradas"] = function()
        local b = xhtml.blocks([[<html><head><title>X</title><style>p{}</style></head><body>
            <h2 id="a">Título &amp; <em>sub</em></h2><p>Um&nbsp;dois &mdash; três&hellip;</p>
            <script>nada()</script><p>linha<br/>quebra &#233;&#x00E7; &laquo;x&raquo; &unknown;</p>
            <!-- comentário --><nav><a>sumário</a></nav><div>fim</div></body></html>]])
        T.eq(#b, 5)
        T.eq(b[1].text, "Título & sub")
        T.eq(b[1].heading, 2)
        T.eq(b[1].anchors[1], "a")
        T.eq(b[2].text, "Um dois — três…")
        T.eq(b[2].heading, nil)
        T.eq(b[3].text, "linha")
        T.eq(b[4].text, "quebra éç «x» &unknown;")
        T.eq(b[5].text, "fim")
    end,
    ["EPUB3: metadados, capítulos do nav e primeira palavra"] = function()
        local book = assert(parse("tests/fixtures/mini.epub"))
        T.eq(book.title, "Livro de Teste & Companhia")
        T.eq(book.author, "Ana Teste")
        T.eq(chapterTitles(book), "Capítulo Um|Capítulo Dois")
        T.eq(book.words[1], "Folha")
        T.eq(book.words[book.chapters[1].first], "Capítulo")
        T.eq(book.words[book.chapters[2].first], "Capítulo")
        local text = table.concat(book.words, " ")
        T.ok(text:find("Era uma vez — disse ela — um leitor muito rápido.", 1, true), text)
        T.ok(text:find("e bilhetes notas é ç.", 1, true), text) -- "&" solto não tem texto legível
        T.ok(not text:find("aparecer", 1, true))
    end,
    ["EPUB2: capítulos pelo toc.ncx, âncora e fonte ofuscada não é DRM"] = function()
        local book = assert(parse("tests/fixtures/epub2.epub"))
        T.eq(book.title, "Livro Dois")
        T.eq(book.author, "Beto & Cia")
        T.eq(chapterTitles(book), "Primeira Parte|Segunda Parte")
        T.eq(book.words[book.chapters[1].first], "Texto")
        T.eq(book.words[book.chapters[2].first], "Texto")
        T.eq(book.words[book.chapters[2].first - 1], "âncora.")
    end,
    ["DRM devolve nil e a mensagem"] = function()
        local book, err = parse("tests/fixtures/drm.epub")
        T.eq(book, nil)
        T.eq(err, DRM_MSG)
        book, err = parse("tests/fixtures/nano/encrypted-content.epub")
        T.eq(book, nil)
        T.eq(err, DRM_MSG)
    end,
    ["vetores do Nano: sumário aninhado, um só documento, prioridade do nav, caminho codificado"] = function()
        local nested = assert(parse("tests/fixtures/nano/nested-toc.epub"))
        T.eq(chapterTitles(nested), "Part One|Chapter One A|Part Two")
        T.eq(nested.words[nested.chapters[2].first], "I")
        local single = assert(parse("tests/fixtures/nano/single-document-toc.epub"))
        T.eq(chapterTitles(single), "I. The Arrival|II. Father and Son")
        T.eq(single.words[single.chapters[2].first], "II")
        local nav = assert(parse("tests/fixtures/nano/epub3-nav-priority.epub"))
        T.eq(chapterTitles(nav), "Nav Chapter Title")
        local encoded = assert(parse("tests/fixtures/nano/encoded-paths.epub"))
        T.eq(chapterTitles(encoded), "Encoded Chapter")
        T.ok(encoded:count() > 0)
    end,
    ["título que é só um código cai para o nome do arquivo"] = function()
        T.eq(epub.chooseTitle("9eb584c00d36480db83df649a6132e61", "/x/Do Androids Dream.epub"), "Do Androids Dream")
        T.eq(epub.chooseTitle("urn:uuid:3f2a6c1e-1b2c-4d5e-8f90-123456789abc", "a/b.epub"), "b")
        T.eq(epub.chooseTitle("", "a/Livro.epub"), "Livro")
        T.eq(epub.chooseTitle("Musashi", "a/x.epub"), "Musashi")
        T.eq(epub.chooseTitle("1984", "a/x.epub"), "1984")
    end,
    ["progresso por item do spine"] = function()
        local a = assert(zip.open("tests/fixtures/mini.epub"))
        local seen = {}
        epub.parse(a, "mini.epub", function(f) seen[#seen + 1] = f end)
        a:close()
        T.eq(#seen, 3)
        T.eq(seen[#seen], 1)
    end,
    ["loader: formatos e mensagens em português"] = function()
        local book, err = loader.open("x.pdf")
        T.eq(book, nil)
        T.ok(err:find("não é suportado", 1, true), err)
        book, err = loader.open("tests/fixtures/nao-existe.epub")
        T.eq(book, nil)
        T.ok(err:find("Não consegui abrir", 1, true), err)
        T.eq(select(2, loader.open("tests/fixtures/drm.epub")), DRM_MSG)
        T.ok(loader.open("tests/fixtures/capitulos.txt"):count() > 5)
        T.eq(loader.open("tests/fixtures/rsvp/sample-expected.rsvp").title, "Letter")
        local src = assert(io.open("tests/fixtures/mini.epub", "rb"))
        local copy = assert(io.open("tests/fixtures/COPIA.EPUB", "wb"))
        copy:write(src:read("*a"))
        src:close()
        copy:close()
        local upper = loader.open("tests/fixtures/COPIA.EPUB")
        os.remove("tests/fixtures/COPIA.EPUB")
        T.eq(upper and upper.title, "Livro de Teste & Companhia") -- extensão sem diferenciar caixa
        local f = assert(io.open("tests/fixtures/vazio.txt", "wb"))
        f:write("\n\n")
        f:close()
        book, err = loader.open("tests/fixtures/vazio.txt")
        os.remove("tests/fixtures/vazio.txt")
        T.eq(book, nil)
        T.eq(err, "Não encontrei texto neste livro.")
    end,
    ["livros da área de trabalho (se existirem)"] = function()
        local sisifo = desktop("O Mito de Sisifo - Albert Camus.epub")
        if sisifo then
            local book = assert(loader.open(sisifo))
            T.ok(book:count() > 10000, "Sísifo com " .. book:count() .. " palavras")
        end
        local got = desktop("1 - A Guerra dos Tronos.epub")
        if got then
            local book = assert(loader.open(got))
            -- sem sumário: um capítulo por página escaneada, pelo <title> "Page N" de cada documento
            T.ok(#book.chapters > 400, #book.chapters .. " capítulos")
            T.eq(book.chapters[1].title, "Notice")
            for k = 2, #book.chapters do T.ok(book.chapters[k].title:match("^Página %d+$"), book.chapters[k].title) end
            T.ok(book:count() > 200000, "Guerra dos Tronos com " .. book:count() .. " palavras")
        end
    end,
    ["EPUB de um documento só avisa o progresso dentro dele"] = function()
        local paras = {}
        for i = 1, 3000 do paras[i] = "<p>Parágrafo " .. i .. " do livro.</p>" end
        local files = {
            ["META-INF/container.xml"] = '<container><rootfiles><rootfile full-path="o.opf"/></rootfiles></container>',
            ["o.opf"] = '<package version="2.0"><metadata><dc:title>Um</dc:title></metadata><manifest>'
                .. '<item id="t" href="t.xhtml" media-type="application/xhtml+xml"/></manifest>'
                .. '<spine><itemref idref="t"/></spine></package>',
            ["t.xhtml"] = "<html><body>" .. table.concat(paras) .. "</body></html>",
        }
        local names = {}
        for n in pairs(files) do names[#names + 1] = n end
        local archive = {
            has = function(_, n) return files[n] ~= nil end,
            read = function(_, n) return files[n] end,
            list = function() return names end,
        }
        local calls = {}
        local book = epub.parse(archive, "um.epub", function(f) calls[#calls + 1] = f end)
        T.eq(book:count(), 3000 * 4)
        T.ok(#calls >= 3, "poucos avisos: " .. #calls)
        for k = 2, #calls do T.ok(calls[k] >= calls[k - 1], "progresso voltou") end
        T.eq(calls[#calls], 1)
    end,
    ["xhtml.blocks avisa o progresso num documento grande"] = function()
        local paras = {}
        for i = 1, 3000 do paras[i] = "<p>Parágrafo " .. i .. ".</p>" end
        local html = "<html><body>" .. table.concat(paras) .. "</body></html>"
        local calls = {}
        local blocks = xhtml.blocks(html, function(f) calls[#calls + 1] = f end)
        T.eq(#blocks, 3000)
        T.ok(#calls >= 4, "poucos avisos: " .. #calls)
        for k = 2, #calls do T.ok(calls[k] > calls[k - 1], "progresso não avançou") end
        T.ok(calls[#calls] < 1)
    end,
}
