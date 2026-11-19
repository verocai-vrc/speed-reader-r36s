local zip = require("zip")
local epub = require("formats.epub")
local xhtml = require("formats.xhtml")
local loader = require("loader")
local marks = require("marks")
local strip = marks.strip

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

-- Livro da área de trabalho pelo nome; aceita um sufixo a mais antes da extensão ("Nome (…).epub").
local function desktop(name)
    local dir = os.getenv("HOME") .. "/Desktop/"
    local f = io.open(dir .. name, "rb")
    if f then f:close() return dir .. name end
    local stem, ext = name:match("^(.*)(%.[^.]+)$")
    local ls = stem and io.popen('ls -1 "' .. dir .. '" 2>/dev/null')
    if not ls then return end
    for entry in ls:lines() do
        if entry:sub(1, #stem) == stem and entry:sub(-#ext) == ext then
            ls:close()
            return dir .. entry
        end
    end
    ls:close()
end

-- EPUB em memória com um documento por item de `docs` ({ title, words, image }), para casos de borda.
local function fakeEpub(docs)
    local files = { ["META-INF/container.xml"] = '<container><rootfiles><rootfile full-path="o.opf"/></rootfiles></container>' }
    local items, refs = {}, {}
    for k, d in ipairs(docs) do
        local img = d.image and ('<img src="f' .. k .. '.png" width="400" height="300"/>') or ""
        local body = d.body or ("<p>" .. string.rep("palavra ", d.words) .. "fim.</p>" .. img)
        files["d" .. k .. ".xhtml"] = "<html><head><title>" .. d.title .. "</title></head><body>" .. body
            .. "</body></html>"
        if d.image then files["f" .. k .. ".png"] = "" end
        for _, f in ipairs(d.files or {}) do files[f] = "" end
        items[#items + 1] = '<item id="d' .. k .. '" href="d' .. k .. '.xhtml" media-type="application/xhtml+xml"/>'
        refs[#refs + 1] = '<itemref idref="d' .. k .. '"/>'
    end
    files["o.opf"] = '<package version="2.0"><metadata><dc:title>Num</dc:title></metadata><manifest>'
        .. table.concat(items) .. "</manifest><spine>" .. table.concat(refs) .. "</spine></package>"
    local names = {}
    for n in pairs(files) do names[#names + 1] = n end
    return {
        has = function(_, n) return files[n] ~= nil end,
        read = function(_, n) return files[n] end,
        readHead = function(_, n, max) return files[n] and files[n]:sub(1, max) end,
        find = function(_, n) return files[n] and { name = n, usize = #files[n] } end,
        list = function() return names end,
    }
end

local function indexOf(book, word)
    for i, w in ipairs(book.words) do if w == word then return i end end
end

local function hasWord(book, word) return indexOf(book, word) ~= nil end

return {
    ["notas: texto, palavra da chamada e links de volta"] = function()
        local book = parse("tests/fixtures/notas.epub")
        T.eq(#book.notes, 3)
        local n1, n2, n3 = book.notes[1], book.notes[2], book.notes[3]
        T.eq(book.words[n1.at], "humana”."); T.eq(n1.label, "1"); T.eq(n1.text, "Texto da nota um, com ênfase.")
        T.eq(book.words[n2.at], "rodapé"); T.eq(n2.label, "2"); T.eq(n2.text, "Nota de rodapé com itálico.")
        T.eq(book.words[n3.at], "Outra"); T.eq(n3.text, "9. Continuação da nota nove.")
        for _, w in ipairs(book.words) do T.ok(not w:find("\238\128", 1, true), "marca vazou: " .. w) end
        T.eq(book.noteRefs, nil)
    end,
    ["notas: chamada e volta que apontam uma para a outra (estilo da China)"] = function()
        local book = assert(epub.parse(fakeEpub({
            { title = "Um", body = [[<p>Texto<a id="e1-back" href="d2.xhtml#e1"><sup>1</sup></a> segue.</p>]] },
            { title = "Notas", body = [[<p class="notes"><a id="e1" href="d1.xhtml#e1-back"><sup>1</sup></a> Nota mútua.</p>]] },
        }), "m.epub"))
        T.eq(#book.notes, 1)
        T.eq(book.words[book.notes[1].at], "Texto"); T.eq(book.notes[1].text, "Nota mútua.")
    end,
    ["notas: número de página com link no índice remissivo não é nota"] = function()
        local book = assert(epub.parse(fakeEpub({
            { title = "Um", body = [[<p><a id="page_5"></a>Página cinco.</p>]] },
            { title = "Índice", body = [[<p>termo <a href="d1.xhtml#page_5">5</a>, outro</p>]] },
        }), "i.epub"))
        T.eq(#book.notes, 0)
    end,
    ["itálico do EPUB nas palavras certas"] = function()
        local book = parse("tests/fixtures/notas.epub")
        T.ok(book:isItalic(indexOf(book, "Lusíadas"))); T.ok(book:isItalic(indexOf(book, "Os")))
        T.ok(not book:isItalic(indexOf(book, "inteiro.")))
        T.ok(not book:isItalic(indexOf(book, "Depois")))
    end,
    ["tabela de dados vira parada e sai do fluxo; tabela de layout fica"] = function()
        local book = parse("tests/fixtures/notas.epub")
        local tab
        for _, im in ipairs(book.images) do if im.kind == "table" then tab = im end end
        T.ok(tab, "tabela não virou parada")
        T.eq(#tab.rows, 3); T.eq(table.concat(tab.rows[1], "|"), "Ano|Preço|Fonte")
        T.eq(table.concat(tab.rows[3], "|"), "2000|25|Jornal"); T.eq(tab.head, 1)
        T.eq(tab.caption, "Preços por ano")
        T.ok(not hasWord(book, "1990")); T.ok(not hasWord(book, "Banco")); T.ok(not hasWord(book, "Preços"))
        T.eq(book.words[tab.at], "Coluna")
        T.ok(hasWord(book, "layout")); T.ok(hasWord(book, "lado."))
    end,
    ["título de capítulo pelo h1 sai sem marcas"] = function()
        local book = assert(epub.parse(fakeEpub({ { title = "x", body = "<h1>Capítulo <em>dois</em></h1><p>texto aqui</p>" } }),
            "t.epub"))
        T.eq(book.chapters[1].title, "Capítulo dois")
    end,
    ["contagens de palavras das fixtures antigas não mudam"] = function()
        T.eq(parse("tests/fixtures/mini.epub"):count(), 42)
        T.eq(parse("tests/fixtures/epub2.epub"):count(), 11)
        T.eq(parse("tests/fixtures/calibre.epub"):count(), 1220)
        T.eq(parse("tests/fixtures/escaneado.epub"):count(), 76)
        T.eq(parse("tests/fixtures/paginas3.epub"):count(), 15)
    end,
    ["páginas: título só com número em capítulo longo não faz livro escaneado"] = function()
        local docs = {}
        for k = 1, 4 do docs[k] = { title = tostring(k), words = 3000, image = k <= 2 } end
        local book = assert(epub.parse(fakeEpub(docs), "num.epub"))
        T.eq(#book.pages, 0); T.eq(#book.images, 2); T.eq(#book.chapters, 4)
        -- capítulos curtos (~1200 palavras, ~10 KB) também não são páginas
        for k = 1, 4 do docs[k] = { title = tostring(k), words = 1200 } end
        T.eq(#assert(epub.parse(fakeEpub(docs), "num.epub")).pages, 0)
        -- o mesmo título em documentos do tamanho de uma página continua sendo livro escaneado
        for k = 1, 4 do docs[k] = { title = tostring(k), words = 100 } end
        book = assert(epub.parse(fakeEpub(docs), "num.epub"))
        T.eq(#book.pages, 4); T.eq(book.pages[1].kind, "escaneada")
    end,
    ["xhtml: blocos, títulos, entidades e tags ignoradas"] = function()
        local b = xhtml.blocks([[<html><head><title>X</title><style>p{}</style></head><body>
            <h2 id="a">Título &amp; <em>sub</em></h2><p>Um&nbsp;dois &mdash; três&hellip;</p>
            <script>nada()</script><p>linha<br/>quebra &#233;&#x00E7; &laquo;x&raquo; &unknown;</p>
            <!-- comentário --><nav><a>sumário</a></nav><div>fim</div></body></html>]])
        T.eq(#b, 5)
        T.eq(strip(b[1].text), "Título & sub")
        T.eq(b[1].heading, 2)
        T.eq(b[1].anchors[1], "a")
        T.eq(b[2].text, "Um dois — três…")
        T.eq(b[2].heading, nil)
        T.eq(b[3].text, "linha")
        T.eq(b[4].text, "quebra éç «x» &unknown;")
        T.eq(b[5].text, "fim")
    end,
    ["xhtml: chamada de nota some e a palavra volta a terminar em ponto"] = function()
        local b = xhtml.blocks([[<p>saga humana”.<a id="e1-back" href="n.xhtml#e1"><sup class="c">1</sup></a> Assim</p>]])
        T.eq(strip(b[1].text), "saga humana”. Assim")
    end,
    ["xhtml: chamada de nota vira marca com destino, id e rótulo"] = function()
        local b = xhtml.blocks([[<p>saga humana”.<a id="e1-back" href="n.xhtml#e1"><sup class="c">1</sup></a> Assim</p>]])
        T.eq(b[1].text, "saga humana”." .. marks.note(1) .. " Assim")
        T.eq(#b.calls, 1)
        T.eq(b.calls[1].href, "n.xhtml#e1"); T.eq(b.calls[1].id, "e1-back"); T.eq(b.calls[1].label, "1")
        local c = xhtml.blocks([[<p>texto<span role="doc-noteref"><a href="#f2">*</a></span> fim</p>]])
        T.eq(c.calls[1].href, "#f2"); T.eq(c.calls[1].label, "*")
        local d = xhtml.blocks([[<p>x<sup id="r3"><a href="#n3">3</a></sup> y</p>]])
        T.eq(d.calls[1].id, "r3"); T.eq(d.calls[1].href, "#n3")
    end,
    ["xhtml: link de volta da nota some sem virar chamada"] = function()
        local b = xhtml.blocks([[<p id="n1"><a role="doc-backlink" href="c.xhtml#r1">1</a> Texto da nota.</p>
            <p><a epub:type="backlink" href="c.xhtml#r2">↩</a>Outra.</p>]])
        T.eq(b[1].text, "Texto da nota."); T.eq(b[2].text, "Outra.")
        T.eq(#b.calls, 0)
    end,
    ["xhtml: itálico vira marcas invisíveis"] = function()
        local O, C = marks.EM_OPEN, marks.EM_CLOSE
        local b = xhtml.blocks([[<p>Uma <em>bela <i>e</i> longa</em> frase <cite>X</cite>.</p>]])
        T.eq(b[1].text, "Uma " .. O .. "bela e longa" .. C .. " frase " .. O .. "X" .. C .. ".")
        local c = xhtml.blocks([[<p><em>a</p><p>b</em> c</p><p>d</p>]])
        T.eq(c[1].text, O .. "a" .. C); T.eq(c[2].text, O .. "b" .. C .. " c"); T.eq(c[3].text, "d")
        T.eq(#xhtml.blocks([[<p>x</p><p><em> </em></p>]]), 1, "bloco só com marcas não existe")
    end,
    ["xhtml: células e legenda de tabela"] = function()
        local b = xhtml.blocks([[<p>Antes.</p><table><caption>Preços</caption><thead><tr><td>Ano</td><td>Valor</td></tr></thead>
            <tr><td>1990</td><td><p>10</p></td></tr></table><p>Depois.</p>]])
        T.eq(b[1].cell, nil)
        T.eq(b[2].text, "Preços"); T.eq(b[2].tableCaption, 1)
        T.eq(b[3].text, "Ano"); T.eq(b[3].cell.table, 1); T.eq(b[3].cell.row, 1); T.eq(b[3].cell.col, 1)
        T.eq(b[3].cell.head, true)
        T.eq(b[6].text, "10"); T.eq(b[6].cell.row, 2); T.eq(b[6].cell.col, 2); T.eq(b[6].cell.head, false)
        T.eq(b[7].text, "Depois."); T.eq(b[7].cell, nil)
    end,
    ["xhtml: notas com colchetes e noteref somem; sup sem link e link com palavras ficam"] = function()
        T.eq(strip(xhtml.blocks([[<p>dito<a href="#n12">[12]</a>.</p>]])[1].text), "dito.")
        T.eq(strip(xhtml.blocks([[<p>texto<a epub:type="noteref" href="#n">a</a> fim</p>]])[1].text), "texto fim")
        T.eq(strip(xhtml.blocks([[<p>texto<span role="doc-noteref">*</span> fim</p>]])[1].text), "texto fim")
        T.eq(xhtml.blocks([[<p>10 m<sup>2</sup></p>]])[1].text, "10 m2")
        T.eq(xhtml.blocks([[<p>veja <a href="c.xhtml#x">o capítulo 2</a></p>]])[1].text, "veja o capítulo 2")
        T.eq(xhtml.blocks([[<p>ver <a href="c.xhtml">3</a></p>]])[1].text, "ver 3") -- sem "#": não é nota
    end,
    ["xhtml: âncora de página no meio da frase vira marca"] = function()
        local b = xhtml.blocks([[<p>antes <a id="page_5" class="x"></a>depois</p>]], nil,
            { pageLabel = function(id) if id == "page_5" then return "5", "id" end end })
        T.eq(b[1].text, "antes depois")
        T.eq(#b[1].parts, 3); T.eq(b[1].parts[1], "antes"); T.eq(b[1].parts[2].mark, "page")
        T.eq(b[1].parts[2].label, "5"); T.eq(b[1].parts[2].source, "id"); T.eq(b[1].parts[3], "depois")
        T.eq(b[1].anchors[1], "page_5")
    end,
    ["xhtml: pagebreak vira marca e o número some"] = function()
        local b = xhtml.blocks([[<p>fim<span epub:type="pagebreak" title="2">2</span> começo <span role="doc-pagebreak">7</span></p>]])
        T.eq(b[1].text, "fim começo")
        T.eq(b[1].parts[2].label, "2"); T.eq(b[1].parts[2].source, "quebra"); T.eq(b[1].parts[4].label, "7")
        local c = xhtml.blocks([[<span epub:type="pagebreak" id="pg1" title="1"/><p>Primeira.</p>]])
        T.eq(c[1].text, ""); T.eq(c[1].parts[1].label, "1"); T.eq(c[2].text, "Primeira.")
        local d = xhtml.blocks([[<div epub:type="pagebreak" aria-label="3">3</div><p>Terceira.</p>]])
        T.eq(d[1].parts[1].label, "3"); T.eq(d[2].text, "Terceira.")
    end,
    ["xhtml: img e image dentro de svg viram marcas"] = function()
        local b = xhtml.blocks([[<p class="image1"><img src="../Images/a.png" width="640" height="400" alt="x"/></p>
            <svg width="500" height="700"><image xlink:href="b.png"/></svg>]])
        T.eq(b[1].text, ""); T.eq(b[1].parts[1].mark, "image"); T.eq(b[1].parts[1].src, "../Images/a.png")
        T.eq(b[1].parts[1].width, 640); T.eq(b[1].parts[1].height, 400); T.eq(b[1].parts[1].alt, "x")
        T.eq(b[1].parts[1].figure, false)
        T.eq(b[2].parts[1].src, "b.png"); T.eq(b[2].parts[1].width, 500); T.eq(b[2].parts[1].height, 700)
    end,
    ["xhtml: figure com figcaption e grupo do calibre com legenda e crédito"] = function()
        local f = xhtml.blocks([[<figure><img src="f.png"/><figcaption>Legenda <em>x</em></figcaption></figure>]])
        T.eq(f[1].parts[1].figure, true); T.eq(strip(f[2].text), "Legenda x"); T.eq(f[2].caption, "caption")
        T.eq(f[1].group, f[2].group)
        local g = xhtml.blocks([[<div class="group"><p class="image1"><img src="c.png"/></p>
            <p class="captiona">© Fulano</p><p class="caption">O imperador.</p></div><p>Texto.</p>]])
        T.eq(g[2].caption, "credit"); T.eq(g[3].caption, "caption"); T.eq(g[4].caption, nil)
        T.eq(g[1].group, g[3].group); T.ok(g[4].group ~= g[1].group)
        T.eq(xhtml.blocks([[<p class="legenda-foto">Foto.</p>]])[1].caption, "caption")
        T.eq(xhtml.blocks([[<p class="credito">Agência</p>]])[1].caption, "credit")
    end,
    ["xhtml: legenda herdada de figcaption e de contêiner; <br> não corta a legenda"] = function()
        local f = xhtml.blocks([[<figure><img src="f.png"/><figcaption><p>Legenda da figura.</p></figcaption></figure>]])
        T.eq(f[2].text, "Legenda da figura."); T.eq(f[2].caption, "caption")
        T.eq(xhtml.blocks([[<div class="caption"><p>Legenda em div.</p></div>]])[1].caption, "caption")
        local b = xhtml.blocks([[<p class="caption">O imperador.<br/>Pintura de 1890.</p><p>Texto.</p>]])
        T.eq(b[1].caption, "caption"); T.eq(b[2].caption, "caption"); T.eq(b[3].caption, nil)
    end,
    ["xhtml: nota ou quebra de página sem fechamento não apaga o resto do documento"] = function()
        local function text(blocks)
            local t = {}
            for _, bl in ipairs(blocks) do t[#t + 1] = bl.text end
            return table.concat(t, " ")
        end
        T.ok(text(xhtml.blocks([[<p>Um<a epub:type="noteref" href="#n1">1</p><p>Dois três.</p>]])):find("Dois três.", 1, true))
        T.ok(text(xhtml.blocks([[<p>Fim<span epub:type="pagebreak" title="5"></p><p>Seguinte.</p>]])):find("Seguinte.", 1, true))
    end,
    ["imagens: legendas em figcaption com parágrafo, em div vizinho e em figure com div"] = function()
        local body = [[<p>Antes.</p><figure><img src="a.png"/><figcaption><p>Legenda A.</p></figcaption></figure>
<p>Meio um.</p><div class="calibre1"><img src="b.png"/></div><p class="caption">Legenda B.</p>
<p>Meio dois.</p><figure><div class="fig"><img src="c.png"/></div><figcaption>Legenda C.</figcaption></figure>
<p>Depois.</p>]]
        local book = assert(epub.parse(fakeEpub({ { title = "Cap", body = body, files = { "a.png", "b.png", "c.png" } } }),
            "f.epub"))
        local caps = {}
        for _, im in ipairs(book.images) do caps[#caps + 1] = im.caption end
        T.eq(table.concat(caps, "|"), "Legenda A.|Legenda B.|Legenda C.")
        T.eq(table.concat(book.words, " "), "Antes. Meio um. Meio dois. Depois.")
    end,
    ["imagens: conteúdo para, capa, ornamento repetido e miniatura não"] = function()
        local book = assert(parse("tests/fixtures/calibre.epub"))
        local names = {}
        for _, im in ipairs(book.images) do names[#names + 1] = im.path:match("[^/]+$") end
        T.eq(table.concat(names, "|"), "mapa.png|figura.png|foto1.png|foto2.png")
        T.eq(book.images[1].path, "OEBPS/Images/mapa.png")
        T.eq(book.images[1].caption, ""); T.eq(book.images[1].credit, "")
        T.eq(book.images[2].caption, "Uma figura pequena.")
        T.eq(book.images[3].caption, "O imperador Guangxu."); T.eq(book.images[3].credit, "© Fulano / Agência")
        T.eq(book.images[4].caption, ""); T.eq(book.images[4].credit, "© Beltrano")
        T.eq(book.images[3].at, book.images[4].at); T.eq(book.images[4].n, 4)
    end,
    ["imagens: legendas e notas fora do fluxo de palavras"] = function()
        local text = table.concat(assert(parse("tests/fixtures/calibre.epub")).words, " ")
        T.ok(text:find("humana”. Assim", 1, true), "nota devia sumir")
        T.ok(text:find("10 m2 exatos", 1, true), "sup sem link fica")
        T.ok(not text:find("Guangxu", 1, true)); T.ok(not text:find("Fulano", 1, true))
        T.ok(not text:find("figura pequena", 1, true))
    end,
    ["imagens: alt só vira legenda quando é texto de verdade"] = function()
        T.eq(epub.usefulAlt("Mapa da Terra-média"), true)
        T.eq(epub.usefulAlt("Mapa"), true)
        for _, alt in ipairs({ "", "Image", "Imagem 3", "Image 38", "capa.jpg", "ROSTO00011o", "img_0042" }) do
            T.eq(epub.usefulAlt(alt), false, alt)
        end
    end,
    ["imagens: fotos de página pela regra dos 80%"] = function()
        local stats = {}
        for k = 1, 10 do stats[k] = { images = 1, hasText = true } end
        stats[11] = { images = 0, hasText = true }
        T.eq(epub.scanImageDocs(stats)[1], true) -- 10 de 11 ≥ 80%
        stats[12], stats[13] = { images = 0, hasText = true }, { images = 2, hasText = true }
        T.eq(next(epub.scanImageDocs(stats)), nil) -- 10 de 13 < 80%
    end,
    ["páginas: âncoras do calibre, inclusive no meio da frase"] = function()
        local book = assert(parse("tests/fixtures/calibre.epub"))
        T.eq(#book.pages, 12); T.eq(book.pages[1].kind, "impressa"); T.eq(book.pages[12].label, "12")
        T.eq(book.words[book.pages[5].first], "depois")
    end,
    ["páginas: EPUB 3 com pagebreak e page-list; números e nota somem"] = function()
        local book = assert(parse("tests/fixtures/paginas3.epub"))
        T.eq(#book.pages, 3); T.eq(book.pages[1].kind, "impressa"); T.eq(book.pages[2].label, "2")
        T.eq(book.words[book.pages[2].first], "segunda")
        local text = table.concat(book.words, " ")
        T.ok(text:find("com texto segunda página aqui. Terceira", 1, true), text)
        local names = {}
        for _, im in ipairs(book.images) do names[#names + 1] = im.path:match("[^/]+$") end
        T.eq(table.concat(names, "|"), "fig.png|svgimg.png")
        T.eq(book.images[1].caption, "Mapa da Terra-média")
    end,
    ["páginas: livro escaneado, sem capítulos, sem fotos e sem o número impresso"] = function()
        local book = assert(parse("tests/fixtures/escaneado.epub"))
        T.eq(#book.pages, 12); T.eq(book.pages[1].kind, "escaneada"); T.eq(book.pages[3].label, "3")
        T.eq(#book.chapters, 0); T.eq(#book.images, 0)
        for k = 2, #book.pages do
            local before = book.words[book.pages[k].first - 1]
            T.ok(not before:match("^%d+$") or before == "1945", "sobrou número: " .. before)
        end
        T.ok(table.concat(book.words, " "):find("ano de 1945", 1, true))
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
        local china = desktop("História da China O Retrato de uma Civilização e de seu Povo (Michael Wood).epub")
        if china then
            local book = assert(loader.open(china))
            T.ok(#book.images >= 71, #book.images .. " imagens")
            local found = false
            for _, im in ipairs(book.images) do if im.caption == "O imperador Guangxu." then found = true end end
            T.ok(found, "legenda do imperador na imagem")
            -- nota grudada: dígitos depois de "." ou ")" que não vêm de número ("humana”.1", "a.C.)2"); "1.000" passa
            for _, w in ipairs(book.words) do T.ok(not w:match("[^%d][%.%)]%d+$"), "nota grudada: " .. w) end
        end
        local got = desktop("1 - A Guerra dos Tronos.epub")
        if got then
            local book = assert(loader.open(got))
            T.eq(#book.images, 0)
            T.ok(#book.pages > 500 and book.pages[1].kind == "escaneada", #book.pages .. " páginas")
            for _, c in ipairs(book.chapters) do T.ok(not c.title:match("^Página %d+$"), c.title) end
            T.ok(book:count() > 200000, "Guerra dos Tronos com " .. book:count() .. " palavras")
        end
        local divina = desktop("divinaComedia.epub")
        if divina then
            local book = assert(loader.open(divina))
            T.ok(#book.pages > 700, #book.pages .. " páginas"); T.eq(#book.images, 0)
        end
        if china then
            local book = assert(loader.open(china))
            -- 601 âncoras; as páginas sem palavras próprias (capa, em branco, encarte de fotos) se fundem
            T.ok(#book.pages >= 580, #book.pages .. " páginas"); T.eq(book.pages[#book.pages].label, "624")
        end
        local musashi = desktop("Eiji Yoshikawa - Musashi-Estação Liberdade.epub")
        if musashi then T.eq(#assert(loader.open(musashi)).pages, 0) end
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
            readHead = function(_, n, max) return files[n] and files[n]:sub(1, max) end,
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
