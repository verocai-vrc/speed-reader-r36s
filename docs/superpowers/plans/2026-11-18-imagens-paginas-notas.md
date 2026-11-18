# Imagens, páginas e notas — plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** a leitura para nas imagens de conteúdo e as mostra numa tela própria, avisa e pausa na virada de página nos três tipos de livro, tira notas, legendas e números de página do fluxo de palavras e mantém o progresso dos livros já começados; o repositório ganha licença MIT, README e créditos.

**Architecture:** o XHTML passa a emitir *marcas* (página, imagem) dentro dos blocos; o `bookbuilder` as converte em posições de palavra; o EPUB escolhe as páginas e classifica as imagens depois de montar o livro; o `Book` guarda `pages` e `images` como listas à parte (como `chapters`). A sessão soma a pausa de página e para nas imagens entre as palavras, sem tocar em `pacing.wordDurationMs`. Uma tela nova (`image_screen`) mostra as imagens.

**Tech Stack:** Lua 5.1 / LuaJIT, LÖVE 11.4 (console) e 11.5 (PC, em `.ferramentas`), zlib via FFI. Testes: `luajit tests/run.lua`.

**Spec:** `docs/superpowers/specs/2026-11-18-imagens-paginas-notas-design.md`

## Global Constraints

- Rodar testes sempre com: `cd leitor-rsvp && source tools/env.sh && luajit tests/run.lua` → última linha `N ok, 0 falhas`. A base de hoje é `97 ok, 0 falhas`.
- `tests/test_parity.lua` e `app/lib/pacing.lua` **não mudam**. As pausas novas ficam na sessão.
- Textos de tela em português; nenhum símbolo que a Atkinson não tem (o teste `textos da tela não usam símbolos…` em `tests/test_smoke.lua` vale para os arquivos novos de `app/ui/`). Ícones são desenhados com formas.
- Valores fixados pelo spec: pausa de página padrão **300 ms**, faixa **0–1000**, passo **50** (0 = "Desligada", e o aviso some junto); página virtual **300 palavras**, folga **150**; imagem de conteúdo com menor lado **≥ 200 px**; livro escaneado quando **≥ 50%** dos documentos têm título de página; regra genérica de foto de página com **≥ 80%** dos documentos; páginas por `id` só com **≥ 10** marcas e **≥ 80%** em ordem crescente; legenda com até **5 linhas**; aviso de página por **1500 ms**; zoom **ajustada, 2×, 3×, 4×**; cabeçalho de imagem lido com no máximo **65536** bytes; correção de progresso com janela de **8** palavras; `CACHE_VERSION = 2`.
- Livros com direitos autorais nunca entram no repositório. Testes com livros reais usam o `desktop()` de `tests/test_epub.lua` e pulam quando o arquivo não existe.
- Fixtures EPUB: fonte em `tests/fixtures/<nome>-src/`, gerada por `tools/build-fixtures.sh`; as `.epub` e as `-src` são commitadas.
- Commits em português no estilo do repositório (`feat:`, `fix:`, `test:`, `docs:`), **sem nenhuma linha de atribuição** (regra do Arthur).
- Branch de trabalho: `feat/imagens-e-paginas`.

## Review Focus

1. **Imagem corrompida, formato que o LÖVE não abre ou maior que o limite de textura:** a tela de imagem mostra "Não consigo mostrar esta imagem" com a legenda, e A/B continuam — nunca um erro na tela. Teste na Task 9 (`load` devolvendo erro).
2. **Sair do app (Select+Start) com a tela de imagem aberta:** o progresso fica na palavra antes da imagem e o livro reabre ali. Teste na Task 10 (`cover` grava o índice da parada).
3. **Caderno de fotos (muitas imagens na mesma posição):** A passa uma a uma, "N de M" acompanha, e só depois da última a leitura volta. Teste na Task 9 (galeria de 3) e na Task 10 (retomada).
4. **`id="pN"` usado para parágrafos ou reiniciado a cada capítulo:** não vira página; o livro cai na página virtual. Teste na Task 3 (`paging.choose`).
5. **TXT e .rsvp:** sem imagens, com páginas virtuais e pausa de página funcionando. Teste na Task 8 (sessão com páginas virtuais de um livro TXT).

---

### Task 1: Repositório próprio — licença, créditos e README

**Files:**
- Create: `LICENSE`, `THIRD_PARTY_NOTICES.md`, `README.md`, `docs/img/` (4 capturas)
- Create (cópia): `docs/2026-11-13-leitor-rsvp-design.md` ← `../docs/2026-11-13-leitor-rsvp-design.md`; `docs/superpowers/plans/2026-11-13-leitor-rsvp.md` ← `../docs/superpowers/plans/2026-11-13-leitor-rsvp.md`

**Interfaces:** nenhuma.

- [ ] **Step 1: `LICENSE`** — texto MIT padrão, linha de copyright `Copyright (c) 2026 Arthur`.
- [ ] **Step 2: `THIRD_PARTY_NOTICES.md`** — seções:
  - RSVP Nano (https://github.com/ionutdecebal/rsvpnano): o que veio dele (motor de ritmo portado do `ReadingLoop.cpp`, regras de foco e WPM, fixtures em `tests/fixtures/nano/`, as fontes do pacote) e o aviso MIT original **na íntegra**, com `Copyright (c) 2026 RSVP Nano contributors` (copiar de `~/Documents/esp32 rsvp nano/rsvpnano/LICENSE`).
  - Fontes: Andika, Atkinson Hyperlegible, Courier Prime, Literata, Noto Serif JP, OpenDyslexic — licença SIL OFL 1.1, apontando para `app/fonts/<pasta>/OFL.txt` (todas as seis pastas já têm o arquivo).
- [ ] **Step 3: capturas** — copiar `shots/leitura.png`, `shots/biblioteca.png`, `shots/pagina.png`, `shots/ajustes.png` para `docs/img/` (`shots/` continua no `.gitignore`).
- [ ] **Step 4: `README.md`** em português: o que é (leitor RSVP de uma palavra por vez para o R36S/ArkOS, porte em LÖVE do RSVP Nano), capturas de `docs/img/`, formatos (EPUB, TXT, .rsvp), instalação (`instalar-no-cartao.sh`, atalho em Ports, sistema Livros), tabela de botões (copiar da seção 7.7 do design v1, acrescentando: na tela de imagem A próxima/continuar, B voltar à leitura, L1/R1 zoom, direcional ou analógico move; na visão de página Y abre a imagem), desenvolvimento (`source tools/env.sh && luajit tests/run.lua`, `tools/screenshot.sh`), créditos ("Baseado no RSVP Nano, de Ionuț Decebal" com o link; fontes) e licença (MIT; ver `THIRD_PARTY_NOTICES.md`).
- [ ] **Step 5: copiar os documentos da versão 1** para os caminhos de **Files**.
- [ ] **Step 6: verificar** — `git status --short` lista só os arquivos desta task; `grep -c "RSVP Nano contributors" THIRD_PARTY_NOTICES.md` → `1`.
- [ ] **Step 7: Commit**

```bash
git add LICENSE THIRD_PARTY_NOTICES.md README.md docs/img docs/2026-11-13-leitor-rsvp-design.md docs/superpowers/plans/2026-11-13-leitor-rsvp.md
git commit -m "docs: licença MIT, créditos ao RSVP Nano e README"
```

---

### Task 2: Leitura parcial do zip e tamanho de imagem pelo cabeçalho

**Files:**
- Modify: `app/lib/inflate.lua`, `app/lib/zip.lua`
- Create: `app/lib/imagesize.lua`, `tools/gen_png.py`
- Test: `tests/test_zip.lua`, `tests/test_imagesize.lua` (novo; o executor acha `tests/test_*.lua` sozinho)

**Interfaces:**
- Produces:
  - `inflate.rawPrefix(compressed: string, maxBytes: integer) -> string | nil, err` — até `maxBytes` bytes de saída; entrada truncada **não** é erro (devolve o que saiu). Sem zlib: descomprime tudo com `love.data` e corta.
  - `Archive:readHead(name: string, maxBytes: integer) -> string | nil, err` — método 0: lê só `min(usize, maxBytes)` bytes; método 8: lê no máximo `maxBytes + 4096` bytes comprimidos e usa `rawPrefix`. Mesmos erros de `read` (inexistente, cifrada, método).
  - `imagesize.HEAD_BYTES = 65536`
  - `imagesize.of(head: string) -> w: integer|nil, h: integer|nil, fmt: string|nil` — `fmt` ∈ `"png" | "jpeg" | "gif" | "bmp" | "webp"`; para WebP devolve só o formato (`nil, nil, "webp"`); desconhecido → `nil, nil, nil`.
  - `imagesize.DISPLAYABLE = { png = true, jpeg = true, bmp = true, tga = true }`
  - `tools/gen_png.py <saída.png> <largura> <altura> [r g b]` — PNG de cor sólida só com a biblioteca padrão (zlib + struct); rodar com `python3 -I`.

- [ ] **Step 1: testes que falham**

```lua
-- tests/test_imagesize.lua
local imagesize = require("imagesize")
local function png(w, h) -- assinatura + IHDR
    local function be32(n) return string.char(math.floor(n / 16777216) % 256, math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256) end
    return "\137PNG\r\n\26\n" .. be32(13) .. "IHDR" .. be32(w) .. be32(h) .. "\8\2\0\0\0"
end
return {
    ["png pelo IHDR"] = function()
        local w, h, f = imagesize.of(png(664, 971)); T.eq(w, 664); T.eq(h, 971); T.eq(f, "png")
    end,
    ["jpeg pelo SOF0 depois de um APP1"] = function()
        local app1 = "\255\225\0\8EXIF\0\0"           -- segmento de 8 bytes
        local sof = "\255\192\0\17\8\3\203\2\152"     -- altura 971, largura 664
        local w, h, f = imagesize.of("\255\216" .. app1 .. sof); T.eq(w, 664); T.eq(h, 971); T.eq(f, "jpeg")
    end,
    ["gif e bmp"] = function()
        local w, h = imagesize.of("GIF89a\32\3\88\2"); T.eq(w, 800); T.eq(h, 600)
        local bmp = "BM" .. string.rep("\0", 16) .. "\128\2\0\0" .. "\224\1\0\0"
        w, h = imagesize.of(bmp); T.eq(w, 640); T.eq(h, 480)
    end,
    ["webp sem tamanho e lixo"] = function()
        local w, h, f = imagesize.of("RIFF\0\0\0\0WEBPVP8 "); T.eq(w, nil); T.eq(f, "webp")
        T.eq(select(3, imagesize.of("nada disso")), nil)
    end,
}
```

E em `tests/test_zip.lua`:

```lua
["readHead: começo de entrada guardada e comprimida, e entrada inexistente"] = function()
    local a = assert(zip.open("tests/fixtures/mini.epub"))
    T.eq(a:readHead("mimetype", 5), "appli")                  -- método 0
    local full = assert(a:read("OEBPS/content.opf"))           -- método 8
    T.eq(a:readHead("OEBPS/content.opf", 40), full:sub(1, 40))
    T.eq(a:readHead("OEBPS/content.opf", 10 ^ 7), full)
    T.eq(a:readHead("nao/existe", 10), nil)
    a:close()
end,
```

- [ ] **Step 2: rodar** `luajit tests/run.lua tests/test_imagesize.lua tests/test_zip.lua` → falha (`module 'imagesize' not found` / `readHead` nil).
- [ ] **Step 3: implementar** `inflate.rawPrefix`, `Archive:readHead`, `imagesize.of` (JPEG: percorrer marcadores a partir do byte 3 até um SOF0–SOF15 exceto C4/C8/CC; altura em +5, largura em +7, big-endian) e `tools/gen_png.py`.
- [ ] **Step 4: rodar** os dois arquivos → PASS; depois a suíte inteira → `0 falhas`.
- [ ] **Step 5: Commit** — `git commit -m "feat: leitura parcial do zip e tamanho de imagem pelo cabeçalho"`

---

### Task 3: Páginas e imagens no modelo do livro

**Files:**
- Modify: `app/lib/book.lua`, `app/lib/bookbuilder.lua`
- Create: `app/lib/paging.lua`
- Test: `tests/test_book.lua`, `tests/test_paging.lua` (novo)

**Interfaces:**
- Produces:
  - `Builder:mark(m: table)` — registra `m` com `m.at = #words + 1`. Marcas com `m.mark == "page"` (`label`, `source` ∈ `"lista"|"quebra"|"id"|"escaneada"`) e `m.mark == "image"` (campos livres, preservados).
  - `Builder:paragraphParts(parts: table)` — como `paragraph`, mas `parts` mistura strings (passadas a `text`) e marcas (passadas a `mark`), na ordem.
  - `Builder:dropWords(indices: table)` — remove as palavras dos índices (lista crescente) antes do `build`, remapeando `paraStarts`, `chapters[].first` e `marks[].at` (cada posição recua o número de removidas antes dela).
  - `Builder:build(meta)` — além do que já faz, devolve `book.pages = { {first, label, source}, ... }` (todas as marcas de página, na ordem) e `book.images = { {at, ...campos da marca}, ... }`, descartando páginas com `first > #words` e imagens com `at > #words + 1`.
  - `book.wrap(t)` — `t.pages = t.pages or {}`, `t.images = t.images or {}`.
  - `Book:pageOf(i) -> integer|nil` (índice em `pages`), `Book:pageStartsAt(i) -> integer|nil` (índice `k` com `pages[k].first == i`), `Book:imagesAt(at) -> table` (lista, possivelmente vazia), `Book:ensureVirtualPages()` (se `#pages == 0` e há palavras, `pages = paging.virtual(self, 300, 150)`), `Book:numberImages()` (atribui `images[k].n = k`).
  - `paging.choose(pages: table, wordCount: integer) -> table` — devolve `{ {first, label, kind}, ... }` ordenado e sem `first` repetido (fica o **último** rótulo da mesma posição). Regras: se houver `source` `"lista"` ou `"quebra"`, só elas, `kind = "impressa"`; senão, as `"id"` se `#ids ≥ 10`, `≥ 80%` dos pares consecutivos com rótulo numérico crescente e `wordCount / #ids ≥ 100`, `kind = "impressa"`; senão, as `"escaneada"`, `kind = "escaneada"`; senão `{}`.
  - `paging.virtual(book, size, slack) -> table` — a partir de `start = 1`: `t = start + size`; se `t > n`, para; procura `j` de `t - 1` até `t - 1 + slack` (sem passar de `n`) com `book:endsSentence(j)`; próxima página começa em `j + 1` se achou, senão em `t`. Rótulos `"1"`, `"2"`, …; `kind = "virtual"`.
  - `paging.label(page) -> string` — `"p. 89"`; virtual: `"~p. 12"`.

- [ ] **Step 1: testes que falham** (em `tests/test_paging.lua`, com um livro de frases de 7 palavras montado pelo `bookbuilder`):

```lua
["virtual: 300 palavras cortadas no fim da frase"] = function()
    -- 100 frases de 7 palavras: fins de frase em 7, 14, …, 700
    local pages = paging.virtual(sevenWordBook(100), 300, 150)
    T.eq(#pages, 3)
    T.eq(pages[1].first, 1); T.eq(pages[2].first, 302); T.eq(pages[3].first, 603)
    T.eq(pages[2].label, "2"); T.eq(pages[2].kind, "virtual")
end,
["virtual: sem fim de frase na folga corta em 300"] = function()
    local pages = paging.virtual(noPunctuationBook(700), 300, 150)
    T.eq(pages[2].first, 301); T.eq(pages[3].first, 601)
end,
["choose: lista e quebra na mesma posição viram uma página impressa"] = function()
    local p = paging.choose({ { first = 1, label = "1", source = "quebra" }, { first = 1, label = "1", source = "lista" },
        { first = 40, label = "2", source = "lista" }, { first = 90, label = "7", source = "id" } }, 1000)
    T.eq(#p, 2); T.eq(p[2].label, "2"); T.eq(p[1].kind, "impressa")
end,
["choose: ids crescentes e espaçados viram páginas"] = function()
    local p = paging.choose(ids(12, 300), 12 * 300) -- 12 ids, um a cada 300 palavras
    T.eq(#p, 12); T.eq(p[12].label, "12")
end,
["choose: ids que recomeçam a cada capítulo não são páginas"] = function()
    T.eq(#paging.choose(restartingIds({ 5, 5, 5 }, 300), 4500), 0) -- 1..5, 1..5, 1..5
end,
["choose: ids de parágrafo (20 palavras) e menos de 10 ids não são páginas"] = function()
    T.eq(#paging.choose(ids(40, 20), 800), 0)
    T.eq(#paging.choose(ids(9, 300), 2700), 0)
end,
["choose: escaneadas só quando não há marcas impressas"] = function()
    local p = paging.choose({ { first = 1, label = "1", source = "escaneada" }, { first = 50, label = "2", source = "escaneada" } }, 100)
    T.eq(p[2].kind, "escaneada")
end,
["label: impressa e virtual"] = function()
    T.eq(paging.label({ label = "89", kind = "impressa" }), "p. 89")
    T.eq(paging.label({ label = "12", kind = "virtual" }), "~p. 12")
end,
```

E em `tests/test_book.lua`:

```lua
["marcas: página e imagem viram posições de palavra"] = function()
    local b = bookbuilder.new()
    b:paragraphParts({ "um dois", { mark = "page", label = "5", source = "id" }, "três" })
    b:paragraphParts({ { mark = "image", src = "a.png" } })
    b:paragraph("quatro")
    local book = b:build({ title = "T" })
    T.eq(book.pages[1].first, 3); T.eq(book.pages[1].label, "5")
    T.eq(book.images[1].at, 4); T.eq(book.images[1].src, "a.png")
    T.eq(#book:imagesAt(4), 1); T.eq(#book:imagesAt(3), 0)
end,
["dropWords remapeia parágrafos, capítulos e marcas"] = function()
    local b = bookbuilder.new()
    b:chapter("C1"); b:paragraph("a b 7")
    b:chapter("C2"); b:paragraphParts({ { mark = "page", label = "2", source = "escaneada" }, "c d 8" })
    b:dropWords({ 3, 6 })
    local book = b:build({})
    T.eq(table.concat(book.words, " "), "a b c d")
    T.eq(table.concat(book.paraStarts, ","), "1,3")
    T.eq(book.chapters[2].first, 3); T.eq(book.pages[1].first, 3)
end,
["pageOf, pageStartsAt e ensureVirtualPages"] = function()
    local book = sevenWordBook(100)
    book:ensureVirtualPages()
    T.eq(book:pageOf(301), 1); T.eq(book:pageOf(302), 2)
    T.eq(book:pageStartsAt(302), 2); T.eq(book:pageStartsAt(303), nil)
end,
```

- [ ] **Step 2: rodar** `luajit tests/run.lua tests/test_paging.lua tests/test_book.lua` → FAIL.
- [ ] **Step 3: implementar** `paging.lua` e as mudanças em `bookbuilder.lua`/`book.lua` (`book.lua` faz `require("paging")` dentro dos métodos, para não haver ciclo).
- [ ] **Step 4: rodar** os dois → PASS; suíte inteira → `0 falhas`.
- [ ] **Step 5: Commit** — `git commit -m "feat: páginas e imagens como posições no modelo do livro"`

---

### Task 4: XHTML — notas fora, marcas de página e imagem, legendas

**Files:**
- Modify: `app/lib/formats/xhtml.lua`
- Test: `tests/test_epub.lua` (casos de `xhtml.blocks` com strings)

**Interfaces:**
- Consumes: nada de tasks anteriores.
- Produces: `xhtml.blocks(s, onProgress, opts) -> blocks`, com `opts.pageLabel(id) -> label, source | nil` (opcional). Cada bloco ganha:
  - `parts` (só quando há marcas): strings já decodificadas e normalizadas (vazias omitidas) e marcas `{ mark = "page", label, source }` / `{ mark = "image", src, width, height, alt, figure }` na ordem do documento; `text` continua sendo o texto inteiro sem as marcas;
  - `caption`: `"caption"` para `figcaption` ou classe contendo `caption`/`legenda`; `"credit"` para classe contendo `credit`/`credito`, ou bloco de legenda cujo texto começa com `©` ou `(c)`; `nil` nos demais;
  - `group`: inteiro do contêiner aberto mais próximo entre `figure`, `div`, `section`, `aside` (`0` fora deles); cada abertura recebe um número novo.
  - Blocos só com marcas (texto vazio) são mantidos; blocos vazios sem marcas continuam descartados.
- Regras:
  - **nota** — some o elemento inteiro (com o texto dentro) se tiver `epub:type` contendo `noteref` ou `role="doc-noteref"`, ou se for `<a href>` com `#` e texto visível casando `^[%[%(]?%d+[%]%)]?$` ou um de `* † ‡ §`. `<sup>` sem link fica.
  - **quebra de página** — `epub:type` contendo `pagebreak` ou `role="doc-pagebreak"`: marca `page` com rótulo de `title`, senão `aria-label`, senão o texto; `source = "quebra"`; o texto do elemento some.
  - **âncora de página** — qualquer tag de abertura com `id` para o qual `opts.pageLabel(id)` devolve rótulo: marca `page` com esse rótulo e `source` (além de entrar em `anchors`, como hoje).
  - **imagem** — `<img src>`; e, dentro de `<svg>` (que continua pulado), `<image>` com `xlink:href` ou `href`; `width`/`height` numéricos da própria tag ou, se faltarem, do `<svg>`; `figure = true` dentro de `<figure>`.

- [ ] **Step 1: testes que falham**

```lua
["xhtml: chamada de nota some e a palavra volta a terminar em ponto"] = function()
    local b = xhtml.blocks([[<p>saga humana”.<a id="e1-back" href="n.xhtml#e1"><sup class="c">1</sup></a> Assim</p>]])
    T.eq(b[1].text, "saga humana”. Assim")
end,
["xhtml: notas com colchetes e noteref somem; sup sem link e link com palavras ficam"] = function()
    T.eq(xhtml.blocks([[<p>dito<a href="#n12">[12]</a>.</p>]])[1].text, "dito.")
    T.eq(xhtml.blocks([[<p>texto<a epub:type="noteref" href="#n">a</a> fim</p>]])[1].text, "texto fim")
    T.eq(xhtml.blocks([[<p>10 m<sup>2</sup></p>]])[1].text, "10 m2")
    T.eq(xhtml.blocks([[<p>veja <a href="c.xhtml#x">o capítulo 2</a></p>]])[1].text, "veja o capítulo 2")
end,
["xhtml: âncora de página no meio da frase vira marca"] = function()
    local b = xhtml.blocks([[<p>antes <a id="page_5" class="x"></a>depois</p>]], nil,
        { pageLabel = function(id) if id == "page_5" then return "5", "id" end end })
    T.eq(b[1].text, "antes depois")
    T.eq(#b[1].parts, 3); T.eq(b[1].parts[1], "antes"); T.eq(b[1].parts[2].mark, "page")
    T.eq(b[1].parts[2].label, "5"); T.eq(b[1].parts[2].source, "id"); T.eq(b[1].parts[3], "depois")
end,
["xhtml: pagebreak vira marca e o número some"] = function()
    local b = xhtml.blocks([[<p>fim<span epub:type="pagebreak" title="2">2</span> começo <span role="doc-pagebreak">7</span></p>]])
    T.eq(b[1].text, "fim começo")
    T.eq(b[1].parts[2].label, "2"); T.eq(b[1].parts[2].source, "quebra"); T.eq(b[1].parts[4].label, "7")
end,
["xhtml: img e image dentro de svg viram marcas"] = function()
    local b = xhtml.blocks([[<p class="image1"><img src="../Images/a.png" width="640" height="400" alt="x"/></p>
        <svg width="500" height="700"><image xlink:href="b.png"/></svg>]])
    T.eq(b[1].text, ""); T.eq(b[1].parts[1].src, "../Images/a.png"); T.eq(b[1].parts[1].width, 640)
    T.eq(b[1].parts[1].figure, false)
    T.eq(b[2].parts[1].src, "b.png"); T.eq(b[2].parts[1].height, 700)
end,
["xhtml: figure com figcaption e grupo do calibre com legenda e crédito"] = function()
    local f = xhtml.blocks([[<figure><img src="f.png"/><figcaption>Legenda <em>x</em></figcaption></figure>]])
    T.eq(f[1].parts[1].figure, true); T.eq(f[2].text, "Legenda x"); T.eq(f[2].caption, "caption")
    T.eq(f[1].group, f[2].group)
    local g = xhtml.blocks([[<div class="group"><p class="image1"><img src="c.png"/></p>
        <p class="captiona">© Fulano</p><p class="caption">O imperador.</p></div><p>Texto.</p>]])
    T.eq(g[2].caption, "credit"); T.eq(g[3].caption, "caption"); T.eq(g[4].caption, nil)
    T.eq(g[1].group, g[3].group); T.ok(g[4].group ~= g[1].group)
end,
```

- [ ] **Step 2: rodar** `luajit tests/run.lua tests/test_epub.lua` → os novos FALHAM.
- [ ] **Step 3: implementar** em `xhtml.lua`. Para a nota, ao abrir um `<a href>` com `#`, olhar adiante até o `</a>` (não aninha) e decidir pelo `plainText` do miolo; para `noteref`/`pagebreak`, pular até o fechamento da mesma tag como o `SKIP` já faz.
- [ ] **Step 4: rodar** a suíte inteira → `0 falhas` (os testes antigos de `xhtml.blocks` continuam valendo).
- [ ] **Step 5: Commit** — `git commit -m "feat: xhtml tira chamadas de nota e marca páginas, imagens e legendas"`

---

### Task 5: EPUB — imagens de conteúdo e legendas fora do fluxo

**Files:**
- Modify: `app/lib/formats/epub.lua`, `tools/build-fixtures.sh`
- Create: `tests/fixtures/calibre-src/…` (estrutura abaixo) e `tests/fixtures/calibre.epub`
- Test: `tests/test_epub.lua`

**Interfaces:**
- Consumes: `xhtml.blocks(s, onProgress, opts)` com `parts`/`caption`/`group` (Task 4); `Builder:paragraphParts`, `Builder:mark` (Task 3); `Archive:readHead`, `imagesize.of`, `imagesize.HEAD_BYTES` (Task 2).
- Produces: `epub.parse` devolve `book.images = { {at, path, caption, credit, n}, ... }` só com as imagens que param a leitura (`path` = caminho resolvido no zip; `caption` e `credit` são `""` quando não há). `epub.scanImageDocs(stats) -> set` (pura): `stats[k] = { images = <nº de marcas de imagem>, hasText = bool }`; devolve o conjunto de `k` cujas imagens são fotos de página quando `≥ 80%` dos documentos têm exatamente uma imagem e texto (senão, conjunto vazio).
- Regras (spec 8.3), aplicadas depois do `build`, nesta ordem:
  1. **Legendas** (por documento, antes de mandar os blocos ao builder): para cada bloco com marca de imagem, a sequência contígua de blocos com `caption` **logo depois** dele e no mesmo `group` (ou, se não houver, logo antes) vira `caption`/`credit` da **última** imagem do bloco, juntando vários blocos com espaço; esses blocos **não** entram no fluxo. Bloco de legenda sem imagem ao lado entra como parágrafo normal.
  2. **Capa**: caminhos de `<meta name="cover">`, item com `properties` contendo `cover-image`, imagens dos documentos apontados por `<reference type="cover">`, e imagens dos documentos do começo do spine **sem texto e só com imagens** (antes do primeiro documento com texto).
  3. **Fotos de página**: as dos documentos de livro escaneado (Task 6 liga isso) e as de `scanImageDocs`.
  4. **Repetidas**: o mesmo `path` em mais de uma marca → todas saem.
  5. **Conteúdo**: fica se `figure`, ou `caption`/`credit` não vazios, ou menor lado `≥ 200` (atributos `width`/`height` quando ambos existem; senão `readHead(path, imagesize.HEAD_BYTES)` + `imagesize.of`); tamanho desconhecido sem legenda sai. Arquivo inexistente no zip só fica se tiver legenda.
  6. `alt` vira `caption` só se não houver outra legenda e não for vazio, `Image`, `Imagem`, `Image N`, `Imagem N` nem terminar em extensão de imagem.
  7. `book:numberImages()`.
- **Fixture `calibre-src`** (imita a China), gerar os PNGs com `tools/gen_png.py`:
  - OPF: título "História de Teste", autor "Autor Teste", `<meta name="cover" content="capa-img"/>`, `toc.ncx` com "Capítulo 1" → `Text/texto.xhtml` e "Fotos" → `Text/fotos.xhtml`; spine `capa, texto, fotos, notas`.
  - `Images/`: `capa.png` 300×450, `orn.png` 32×32, `mini.png` 120×80, `mapa.png` 800×600, `figura.png` 150×150, `foto1.png` 640×400, `foto2.png` 400×640.
  - `Text/capa.xhtml`: só `<div><img src="../Images/capa.png" alt="Capa"/></div>`.
  - `Text/texto.xhtml`: 12 âncoras vazias `<a id="page_N"></a>` (N = 1..12), com **110 palavras** de texto entre uma âncora e a seguinte (para passar na regra de ≥ 100 palavras por página do `paging.choose`; gerar o texto com um laço ao criar a fixture e commitar o resultado), com `page_5` no meio da frase `… antes <a id="page_5"></a>depois …`; a frase `… da história humana”.<a id="e1-back" href="notas.xhtml#e1"><sup>1</sup></a> Assim como …`; `área de 10 m<sup>2</sup> exatos`; `orn.png` em dois parágrafos `<p class="center">`; `mini.png` uma vez sem legenda; `<p class="image"><img src="../Images/mapa.png" alt=""/></p>`; depois `<figure><img src="../Images/figura.png" alt="Figura"/><figcaption>Uma figura pequena.</figcaption></figure>`.
  - `Text/fotos.xhtml`: `<div class="group"><p class="image1"><img src="../Images/foto1.png" alt=""/></p><p class="captiona">© Fulano / Agência</p><p class="caption">O imperador Guangxu.</p></div><div class="group"><p class="image1"><img src="../Images/foto2.png" alt=""/></p><p class="captiona">© Beltrano</p></div>`.
  - `Text/notas.xhtml`: `<p><a id="e1" href="texto.xhtml#e1-back">1</a> Nota de teste.</p>`.

- [ ] **Step 1: criar a fixture** e acrescentar `calibre-src:calibre.epub` ao laço de `tools/build-fixtures.sh`; rodar `tools/build-fixtures.sh` → `fixtures ok`.
- [ ] **Step 2: testes que falham**

```lua
["imagens: conteúdo para, capa, ornamento repetido e miniatura não"] = function()
    local book = assert(parse("tests/fixtures/calibre.epub"))
    local paths = {}
    for _, im in ipairs(book.images) do paths[#paths + 1] = im.path:match("[^/]+$") end
    T.eq(table.concat(paths, "|"), "mapa.png|figura.png|foto1.png|foto2.png")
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
["imagens: fotos de página pela regra dos 80%"] = function()
    local stats = {}
    for k = 1, 10 do stats[k] = { images = 1, hasText = true } end
    stats[11] = { images = 0, hasText = true }
    T.eq(epub.scanImageDocs(stats)[1], true)   -- 10 de 11 ≥ 80%
    stats[12], stats[13] = { images = 0, hasText = true }, { images = 2, hasText = true }
    T.eq(next(epub.scanImageDocs(stats)), nil) -- 10 de 13 < 80%
end,
```

E, no teste `livros da área de trabalho (se existirem)`, acrescentar:

```lua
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
```

- [ ] **Step 3: rodar** `luajit tests/run.lua tests/test_epub.lua` → os novos FALHAM.
- [ ] **Step 4: implementar** em `epub.lua`: guardar em cada marca de imagem o documento (`doc = i`) e o caminho resolvido (`resolve(dirOf(item.path), src)` sem fragmento); trocar `b:paragraph(block.text)` por `b:paragraphParts(block.parts)` quando houver `parts`; aplicar as regras 1–7.
- [ ] **Step 5: rodar** a suíte inteira → `0 falhas`.
- [ ] **Step 6: Commit** — `git commit -m "feat: imagens de conteúdo do EPUB com legenda e crédito fora do fluxo"`

---

### Task 6: EPUB — páginas marcadas e livros escaneados

**Files:**
- Modify: `app/lib/formats/epub.lua`, `tools/build-fixtures.sh`
- Create: `tests/fixtures/escaneado-src/…`, `tests/fixtures/escaneado.epub`, `tests/fixtures/paginas3-src/…`, `tests/fixtures/paginas3.epub`
- Test: `tests/test_epub.lua`

**Interfaces:**
- Consumes: `opts.pageLabel` do `xhtml.blocks` (Task 4); `Builder:mark`, `Builder:dropWords`, `paging.choose` (Task 3); `Archive:readHead` (Task 2); regra 3 das imagens (Task 5).
- Produces: `epub.parse` devolve `book.pages` já escolhidas por `paging.choose` (sem virtuais).
- Regras (spec 8.4):
  - **Lista de páginas**: `<nav epub:type="page-list">` (EPUB 3) e `<pageList>`/`<pageTarget>` do NCX (rótulo em `<navLabel><text>`), resolvidos para `caminho → id → rótulo`; no `pageLabel` do documento, esses ids dão `source = "lista"`.
  - **Ids por padrão**: `^page[_-]?(%d+)$`, `^pg[_-]?(%d+)$`, `^p[_-]?(%d+)$` (sem diferenciar maiúsculas) dão o número com `source = "id"`; a validação fica com `paging.choose`.
  - **Escaneado**: antes de ler os documentos, `readHead(item.path, 4096)` de cada documento do spine e o `<title>`; títulos `Page N`, `Página N` ou só `N`. Se `≥ 50%` casam, o livro é escaneado: no início de cada documento que casa, `b:mark({ mark = "page", label = N, source = "escaneada" })`, o título **não** vira capítulo, e as imagens desses documentos são fotos de página (regra 3 da Task 5).
  - **Número no fim da página escaneada**: depois de cada documento escaneado, se a última palavra é inteiro (`^%d+$`), guardar `{ index, delta = valor - N }`; no fim, se o `delta` mais comum aparece em `≥ 50%` dos documentos escaneados, `b:dropWords` com os índices desse `delta`.
- **Fixture `escaneado-src`** (imita Guerra dos Tronos/Divina): `nav.xhtml` com sumário vazio; 12 documentos `page_N.html` com `<title>Page N</title>` e `<p>Texto da página N termina aqui. M</p><img src="image_N.png" alt="Image N"/>`, em que `M = N + 1`, exceto a página 7 (`<p>Texto da página 7 termina no ano de 1945</p>`) e a página 12 (`<p>Texto da página 12 chega ao fim.</p>`); `image_N.png` 400×600 (12 arquivos distintos).
- **Fixture `paginas3-src`** (EPUB 3 padrão), spine `capa, cap1`: `nav.xhtml` com sumário ("Capítulo 1" → `cap1.xhtml`) e `page-list` com `cap1.xhtml#pg1`, `#pg2`, `#pg3` (rótulos 1, 2, 3); `capa.xhtml` com `<img src="img/cover.png"/>` e o item `cover.png` com `properties="cover-image"` (300×450); `cap1.xhtml` com `<span epub:type="pagebreak" id="pg1" title="1"/>` (sem texto, direto no `<body>`, antes do primeiro parágrafo), `<p>Primeira página com texto<a epub:type="noteref" href="#n1">a</a> <span epub:type="pagebreak" role="doc-pagebreak" id="pg2" title="2">2</span>segunda página aqui.</p>`, depois `<div epub:type="pagebreak" id="pg3" aria-label="3">3</div><p>Terceira página.</p>`, `<figure><img src="img/fig.png"/><figcaption>Mapa da Terra-média</figcaption></figure>` (`fig.png` 120×90) e `<svg xmlns:xlink="http://www.w3.org/1999/xlink"><image width="500" height="700" xlink:href="img/svgimg.png"/></svg>` (`svgimg.png` 500×700).

- [ ] **Step 1: criar as fixtures**, acrescentar `escaneado-src:escaneado.epub` e `paginas3-src:paginas3.epub` ao script e rodar `tools/build-fixtures.sh` → `fixtures ok`.
- [ ] **Step 2: testes que falham**

```lua
["páginas: âncoras do calibre, inclusive no meio da frase"] = function()
    local book = assert(parse("tests/fixtures/calibre.epub"))
    T.eq(#book.pages, 12); T.eq(book.pages[1].kind, "impressa"); T.eq(book.pages[12].label, "12")
    T.eq(book.words[book.pages[5].first], "depois")
end,
["páginas: EPUB 3 com pagebreak e page-list; números e nota somem"] = function()
    local book = assert(parse("tests/fixtures/paginas3.epub"))
    T.eq(#book.pages, 3); T.eq(book.pages[2].label, "2"); T.eq(book.words[book.pages[2].first], "segunda")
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
```

E trocar, no teste `livros da área de trabalho (se existirem)`, o bloco da Guerra dos Tronos por:

```lua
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
if china then -- reaproveita a variável da Task 5
    local book = assert(loader.open(china))
    T.ok(#book.pages >= 590, #book.pages .. " páginas"); T.eq(book.pages[#book.pages].label, "624")
end
local musashi = desktop("Eiji Yoshikawa - Musashi-Estação Liberdade.epub")
if musashi then T.eq(#assert(loader.open(musashi)).pages, 0) end
```

- [ ] **Step 3: rodar** `luajit tests/run.lua tests/test_epub.lua` → os novos FALHAM.
- [ ] **Step 4: implementar** em `epub.lua`; manter o comportamento antigo (`translatePage` → capítulo) para livros **não** escaneados.
- [ ] **Step 5: rodar** a suíte inteira → `0 falhas`. Medir o tempo de `loader.open` da Guerra dos Tronos nesta branch e num `git worktree` temporário de `feat/leitor-rsvp` (mesmo comando `luajit`, mesmo `package.path`); o aumento tem que ficar **abaixo de 20%**. Remover o worktree depois.
- [ ] **Step 6: Commit** — `git commit -m "feat: páginas impressas e escaneadas no EPUB"`

---

### Task 7: Cache v2 e correção do progresso

**Files:**
- Modify: `app/lib/store.lua`, `app/ui/loading_screen.lua`, `app/ui/reader_screen.lua` (só `enter` e `save`)
- Create: `app/lib/relocate.lua`
- Test: `tests/test_store.lua`, `tests/test_relocate.lua` (novo)

**Interfaces:**
- Consumes: `book.pages`, `book.images`, `Book:ensureVirtualPages`, `Book:numberImages`, `Book:sentenceStart` (Task 3).
- Produces:
  - `store.CACHE_VERSION = 2`. `Store:saveBook` grava, depois dos capítulos: uma linha com o nº de páginas **não virtuais** e uma linha por página `first\tkind\tlabel`; uma linha com o nº de imagens e uma por imagem `at\tpath\tcaption\tcredit` (com `escape`). `Store:loadBook` lê e chama `numberImages()`; cabeçalho diferente de `"LRSVP1 2"` → `nil`.
  - `Store:loadOldWords(key) -> words|nil` — lê um cache `"LRSVP1 1"` (formato antigo) e devolve só as palavras.
  - `relocate.index(oldWords: table|nil, oldIndex: integer, oldCount: integer|nil, book) -> integer` — janela = `oldWords[oldIndex .. oldIndex + 7]`, cada palavra normalizada por `w:gsub("([^%d])%d+$", "%1")` (nos dois lados); escolhe a ocorrência da janela no livro novo mais próxima de `guess = floor(oldIndex * book:count() / oldCount + 0.5)` (ou `oldIndex`, sem `oldCount`); sem `oldWords` ou sem ocorrência, devolve `book:sentenceStart(clamp(guess))`.
  - Progresso: `reader_screen:save` acrescenta `cacheVersion = store.CACHE_VERSION`. Em `reader_screen:enter`, se `p` existe e `(p.cacheVersion or 1) < store.CACHE_VERSION`, o índice inicial é `relocate.index(self.item.oldWords, p.index, p.count, self.book)`.
  - `loading_screen`: com cache v2, `cached:ensureVirtualPages()`; sem ele, `item.oldWords = store:loadOldWords(item.key)` **antes** de processar, `store:saveBook` e só então `book:ensureVirtualPages()`.

- [ ] **Step 1: testes que falham**

```lua
-- tests/test_store.lua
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
```

Ajudantes de `tests/test_relocate.lua`: `words(s)` divide `s` por espaço; `bookOf(s)` monta um livro de um parágrafo com o `bookbuilder`; `indexOf(list, w)` é o primeiro índice de `w`.

```lua
-- tests/test_relocate.lua
["acha o trecho depois de a legenda e a nota saírem"] = function()
    local old = words("Antes vem isto. O imperador Guangxu. Ele governou o império humana”.1 Assim como seus contemporâneos foram")
    local new = bookOf("Antes vem isto. Ele governou o império humana”. Assim como seus contemporâneos foram")
    local at = indexOf(old, "governou")
    T.eq(new.words[relocate.index(old, at, #old, new)], "governou")
end,
["sem cache antigo: posição proporcional no início da frase"] = function()
    local new = bookOf("Um dois três. Quatro cinco seis. Sete oito nove.")
    T.eq(relocate.index(nil, 10, 18, new), 4) -- palpite 5 ("cinco") recua para "Quatro"
end,
```

- [ ] **Step 2: rodar** `luajit tests/run.lua tests/test_store.lua tests/test_relocate.lua` → FAIL.
- [ ] **Step 3: implementar** `store.lua`, `relocate.lua`, e os ajustes de `loading_screen.lua` e `reader_screen.lua`.
- [ ] **Step 4: rodar** a suíte inteira → `0 falhas`.
- [ ] **Step 5: Commit** — `git commit -m "feat: cache v2 com páginas e imagens e correção do progresso salvo"`

---

### Task 8: Sessão — pausa na virada de página e parada nas imagens

**Files:**
- Modify: `app/lib/session.lua`, `app/lib/store.lua` (`DEFAULT_CONFIG`)
- Test: `tests/test_session.lua`

**Interfaces:**
- Consumes: `Book:pageStartsAt`, `Book:imagesAt`, `book.pages`, `paging.label` (Task 3).
- Produces:
  - `DEFAULT_CONFIG` ganha `pageDelayMs = 300` e `showImages = true`.
  - `S:duration()` = `pacing.wordDurationMs(...)` + `cfg.pageDelayMs` quando `book:pageStartsAt(i + 1)` devolve `k > 1`; a chave de memória inclui `pageDelayMs`.
  - Ao avançar de `i` para `i + 1` cruzando o início de página `k > 1` com `pageDelayMs > 0`: guarda `self.pageTurn = { page = book.pages[k], at = now }`. `S:lastPageTurn() -> page|nil, atMs|nil`.
  - Parada: no `update`, depois da checagem de `pendingPause` e antes de `self.i = self.i + 1`, se `cfg.showImages` e `#book:imagesAt(i + 1) > 0`: pausa e guarda `self.imageStop = i + 1`. No fim do livro (`i >= n`), se há imagens em `n + 1` ainda não mostradas, guarda `imageStop = n + 1` em vez de `endReached`. Em `play(now)`, com `i == 1`, imagens em `1` e `not self.startImagesShown`: não toca, guarda `imageStop = 1` e marca `startImagesShown = true`.
  - `S:takeImageStop() -> at|nil` (devolve e limpa).
  - `S:continueAfterImages(at, now)` — se `at <= n`: `seek(at)` e `play(now)`; senão `endReached = true` e fica parado (marca que as imagens finais já foram vistas, para `play` depois do fim recomeçar como hoje).
  - Saltos (`seek`, `sentence`, `paragraph`, `chapter`) não geram `pageTurn` nem `imageStop`.

- [ ] **Step 1: testes que falham.** Ajudantes: `cfg(wpm, extra)` passa a mesclar `extra` no `cfg` de hoje; `withPages(text, firsts)` monta um parágrafo com o `bookbuilder` e põe `book.pages` com uma página por posição de `firsts` (rótulos `"1"`, `"2"`, …, `kind = "impressa"`); `withImages(text, ats)` põe uma marca de imagem em cada posição de `ats` e chama `numberImages()`.

```lua
["página: a pausa entra só na virada, ao avançar"] = function()
    local book = withPages("a b c d", { 1, 3 })      -- páginas começam nas palavras 1 e 3
    local s = session.new(book, cfg(300, { pageDelayMs = 300 }), 1)
    s:play(0); s:update(200); T.eq(s:index(), 2)
    s:update(699); T.eq(s:index(), 2)                 -- 200 + 300
    s:update(700); T.eq(s:index(), 3)
    local page, at = s:lastPageTurn(); T.eq(page.label, "2"); T.eq(at, 700)
end,
["página: desligada não pausa nem avisa; salto não avisa"] = function()
    local s = session.new(withPages("a b c d", { 1, 3 }), cfg(300, { pageDelayMs = 0 }), 1)
    s:play(0); s:update(200); s:update(400); T.eq(s:index(), 3); T.eq(s:lastPageTurn(), nil)
    local s2 = session.new(withPages("a b c d", { 1, 3 }), cfg(300, { pageDelayMs = 300 }), 1)
    s2:seek(3); T.eq(s2:lastPageTurn(), nil)
end,
["imagem: para depois da palavra anterior e continua dela"] = function()
    local s = session.new(withImages("a b c d", { 3 }), cfg(300, { showImages = true }), 1)
    s:play(0); s:update(200); s:update(400)
    T.eq(s:index(), 2); T.ok(not s:playing()); T.eq(s:takeImageStop(), 3); T.eq(s:takeImageStop(), nil)
    s:continueAfterImages(3, 500); T.eq(s:index(), 3); T.ok(s:playing())
end,
["imagem: desligada não para; imagem no fim e no começo"] = function()
    local off = session.new(withImages("a b c", { 3 }), cfg(300, { showImages = false }), 1)
    off:play(0); off:update(200); off:update(400); T.eq(off:index(), 3)
    local fim = session.new(withImages("a b", { 3 }), cfg(300, { showImages = true }), 1)
    fim:play(0); fim:update(200); fim:update(400)
    T.eq(fim:takeImageStop(), 3); T.ok(not fim:atEnd())
    fim:continueAfterImages(3, 500); T.ok(fim:atEnd())
    local ini = session.new(withImages("a b", { 1 }), cfg(300, { showImages = true }), 1)
    ini:play(0); T.ok(not ini:playing()); T.eq(ini:takeImageStop(), 1)
    ini:continueAfterImages(1, 10); T.ok(ini:playing()); T.eq(ini:takeImageStop(), nil)
end,
["TXT: páginas virtuais também pausam"] = function() -- Review Focus 5
    local book = require("formats.txt").parse(string.rep("Uma frase com exatamente sete palavras aqui. ", 100), "x.txt")
    book:ensureVirtualPages()
    T.eq(#book.pages, 3); T.eq(#book.images, 0); T.eq(book.pages[2].first, 302)
    local s = session.new(book, cfg(300, { pageDelayMs = 300 }), 301)
    T.eq(s:duration(), require("pacing").wordDurationMs(book.words[301], book.words[302], s.cfg) + 300)
end,
```

- [ ] **Step 2: rodar** `luajit tests/run.lua tests/test_session.lua` → FAIL.
- [ ] **Step 3: implementar** em `session.lua` e `store.lua`.
- [ ] **Step 4: rodar** a suíte inteira → `0 falhas` (inclusive `test_parity.lua`, sem alteração).
- [ ] **Step 5: Commit** — `git commit -m "feat: pausa na virada de página e parada nas imagens na sessão"`

---

### Task 9: Tela de imagem

**Files:**
- Create: `app/ui/image_screen.lua`
- Modify: `app/lib/input.lua`, `app/main.lua` (só `ctx.held`)
- Test: `tests/test_ui.lua`

**Interfaces:**
- Consumes: registros de imagem `{ at, path, caption, credit, n }` (Tasks 5/7); `zip.open`, `Archive:read` (existentes); `draw.*` (existentes).
- Produces:
  - `I:isHeld(name) -> bool` em `input.lua`; `main.lua` põe `ctx.held = function(name) return inp:isHeld(name) end`.
  - `image_screen.new(opts)` — `opts.images` (lista em sequência), `opts.total` (nº de imagens do livro), `opts.bookPath`, `opts.onDone(reason)` com `reason` `"fim"` (A depois da última) ou `"pular"` (B), `opts.load(bookPath, path) -> image|nil, err` (padrão `image_screen.loadImage`).
  - Botões: `a` → próxima imagem ou fim; `b` → fim imediato com `"pular"`; `l1`/`r1` → zoom; ao terminar, a tela faz `self.app:pop()` e depois `opts.onDone(reason)`. Direções: o `update(now)` move a vista enquanto `ctx.held("left"|"right"|"up"|"down")` (o analógico já chega como direção), em px/s escolhidos pelo construtor; os eventos de botão de direção são ignorados.
  - Cada troca de imagem e o `leave` chamam `image:release()` na imagem anterior, se existir.
  - Funções puras: `M.ZOOMS = { 1, 2, 3, 4 }` (multiplicam a escala ajustada); `M.fitScale(iw, ih, aw, ah) -> number` = `min(aw / iw, ah / ih, 2)`; `M.clampCenter(cx, cy, iw, ih, scale, aw, ah) -> cx, cy` (eixo em que a imagem escalada cabe → centro `i/2`; senão a borda não entra na área); `M.counter(n, total) -> "N de M"`.
  - `M.loadImage(bookPath, path)` — zip → `love.filesystem.newFileData` → `love.image.newImageData` → recusa se largura ou altura passar de `love.graphics.getSystemLimits().texturesize` → `love.graphics.newImage`; tudo em `pcall`; erro → `nil, "Não consigo mostrar esta imagem"`.
  - Desenho: imagem na área acima da legenda e do rodapé; legenda embaixo (até 5 linhas, depois fonte menor, depois reticências) e crédito menor; rodapé com `draw.hints` (`A` "próxima" ou "continuar" na última, `B` "voltar à leitura", `L1/R1` "zoom", e "mover" quando houver zoom, usando os ícones de direção já existentes em `draw.hints`) e `M.counter` à direita; com erro, o texto do erro no lugar da imagem.

- [ ] **Step 1: testes que falham**

```lua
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
```

- [ ] **Step 2: rodar** `luajit tests/run.lua tests/test_ui.lua` → FAIL.
- [ ] **Step 3: implementar** `image_screen.lua`, `I:isHeld` e `ctx.held`.
- [ ] **Step 4: rodar** a suíte inteira → `0 falhas` (o teste de símbolos de `test_smoke.lua` cobre o arquivo novo).
- [ ] **Step 5: Commit** — `git commit -m "feat: tela de imagem com legenda, zoom e movimento"`

---

### Task 10: Leitura, aviso de página, ajustes e visão de página

**Files:**
- Modify: `app/ui/reader_screen.lua`, `app/ui/settings_screen.lua`, `app/ui/page_screen.lua`
- Test: `tests/test_ui.lua`

**Interfaces:**
- Consumes: `S:takeImageStop`, `S:continueAfterImages`, `S:lastPageTurn` (Task 8); `image_screen.new` (Task 9); `paging.label` (Task 3); `Book:imagesAt` (Task 3).
- Produces:
  - `reader_screen:update(now)`: depois de `s:update(now)`, `local at = s:takeImageStop()`; se houver, `self:save(now)` e `self.app:push(image_screen.new({ images = book:imagesAt(at), total = #book.images, bookPath = self.item.path, onDone = function() s:continueAfterImages(at, self.ctx.now()) end }))` (A no fim e B continuam igual).
  - `M.PAGE_NOTICE_MS = 1500`; `M.pageNotice(s, now) -> string|nil` = `paging.label(page)` se `s:lastPageTurn()` aconteceu há menos de 1500 ms; `drawBottom` mostra o aviso mesmo com o progresso oculto.
  - Ajustes: linhas novas **"Mostrar imagens"** (Sim/Não, alterna `showImages`) e **"Pausa na virada de página"** (valor `"Desligada"` quando 0, senão `"<n> ms"`; muda de 50 em 50 entre 0 e 1000), logo depois de "Palavras complexas".
  - Visão de página: em `show(p)`, `self.images` = imagens com `first ≤ at ≤ last` (e `at = last + 1` se `last == book:count()`); desenha um ícone de imagem (retângulo com montanha, feito com formas) antes da palavra `at` (ou no fim da última linha); com `#self.images > 0`, dica `{ "Y", "imagem" }` e `y` empurra `image_screen` com essas imagens e `onDone` vazio (A e B voltam à visão de página).

- [ ] **Step 1: testes que falham.** Ajudantes:
  - `readerWithImageAt(at)`: livro `"a b c d"` com uma marca de imagem em `at` e `numberImages()`; `reader_screen.new({ path = "x.epub", rel = "x.epub", key = "k", title = "X" }, book)` com `ctx = { cfg = <cópia de store.DEFAULT_CONFIG>, now = function() return 0 end, theme = function() return {} end, store = <stub> }`, cujo stub tem `loadProgress` (devolve `nil`), `saveProgress` (anota em `saved`) e `saveConfig` (nada); `app.push` anota em `pushed`. Chama `enter()` e devolve `r, pushed, saved`.
  - `fakeSession(turn)`: tabela com `lastPageTurn = function() return turn.page, turn.at end`.
  - `row(label)`: a linha de `settings_screen.ROWS` com esse `label`.

```lua
["leitura: parada na imagem abre a tela e A no fim continua da palavra seguinte"] = function()
    local r, pushed = readerWithImageAt(3)            -- livro "a b c d", imagem em 3
    r.session:play(0); r:update(200); r:update(400)
    T.eq(pushed[1].opts.images[1].n, 1)
    pushed[1].opts.onDone("fim")
    T.eq(r.session:index(), 3); T.ok(r.session:playing())
end,
["leitura: sair com a tela de imagem aberta grava a palavra antes dela"] = function() -- Review Focus 2
    local r, _, saved = readerWithImageAt(3)
    r.session:play(0); r:update(200); r:update(400)
    r:cover()
    T.eq(saved[#saved].index, 2); T.eq(saved[#saved].cacheVersion, 2)
end,
["leitura: aviso de página por 1,5 s"] = function()
    local Reader = require("reader_screen")
    local s = fakeSession({ page = { label = "89", kind = "impressa" }, at = 1000 })
    T.eq(Reader.pageNotice(s, 2499), "p. 89"); T.eq(Reader.pageNotice(s, 2500), nil)
end,
["ajustes: mostrar imagens e pausa na virada de página"] = function()
    local cfg = { showImages = true, pageDelayMs = 300 }
    local img, page = row("Mostrar imagens"), row("Pausa na virada de página")
    img.change(cfg, 1); T.eq(cfg.showImages, false); T.eq(img.value(cfg), "Não")
    page.change(cfg, 1); T.eq(cfg.pageDelayMs, 350)
    cfg.pageDelayMs = 0; T.eq(page.value(cfg), "Desligada"); page.change(cfg, -1); T.eq(cfg.pageDelayMs, 0)
    cfg.pageDelayMs = 1000; page.change(cfg, 1); T.eq(cfg.pageDelayMs, 1000)
end,
["página: Y abre a imagem do parágrafo e a leitura não anda"] = function()
    local r, pushed = readerWithImageAt(3)
    local s = require("page_screen").new(r)
    s.app = { push = function(_, scr) pushed[#pushed + 1] = scr end, pop = function() end }
    s.ctx = r.ctx; s:enter()
    T.eq(#s.images, 1); s:button("y")
    pushed[#pushed].opts.onDone("fim")
    T.eq(r.session:index(), 1); T.ok(not r.session:playing())
end,
```

(`image_screen.new` guarda `opts` em `self.opts`, para os testes lerem.)

- [ ] **Step 2: rodar** `luajit tests/run.lua tests/test_ui.lua` → FAIL.
- [ ] **Step 3: implementar** em `reader_screen.lua`, `settings_screen.lua` e `page_screen.lua`.
- [ ] **Step 4: rodar** a suíte inteira → `0 falhas`.
- [ ] **Step 5: Commit** — `git commit -m "feat: leitura para nas imagens, avisa a página e ganha os novos ajustes"`

---

### Task 11: Verificação com os livros reais e no console

**Files:** nenhum código; capturas em `shots/` (fora do git).

- [ ] **Step 1: suíte inteira** — `source tools/env.sh && luajit tests/run.lua` → `0 falhas`, com os testes de livros reais rodando (os livros estão na Área de Trabalho).
- [ ] **Step 2: capturas no PC** com `tools/screenshot.sh` (dados novos a cada vez):
  - China no caderno de fotos: gravar em `LEITOR_DADOS` um progresso (`store:saveProgress`, com `cacheVersion = 2`) cujo índice é a palavra logo antes do `at` das imagens do caderno (pegar com `luajit` + `loader.open`), e rodar `tools/screenshot.sh imagem-china "a,wait:1500" "China"`; conferir a legenda, o crédito e "1 de N".
  - Zoom: mesma tela com `r1,r1` → `shots/imagem-zoom.png`.
  - Aviso de página: Musashi lendo até a primeira virada (`~p. 2`) → `shots/aviso-pagina.png`.
  - Ajustes com as duas linhas novas → `shots/ajustes-novos.png`.
  - Olhar cada captura (Read da imagem) antes de seguir.
- [ ] **Step 3: progresso antigo** — copiar o `dados/` atual do cartão (ou um progresso v1 de teste com cache v1) para um diretório temporário, abrir a China com `LEITOR_DADOS` apontando para ele e conferir que a primeira palavra mostrada é a mesma de antes da atualização.
- [ ] **Step 4: roteiro do console para o Arthur** (instalar com `instalar-no-cartao.sh` com o cartão no leitor):
  - imagem de ~700×1000 aparece em menos de 1 s; zoom e movimento fluidos;
  - Guerra dos Tronos abre na primeira vez em tempo parecido com o de antes;
  - o progresso da China volta no lugar certo;
  - Select+Start na tela de imagem volta ao ES e o livro reabre na palavra antes da imagem.
- [ ] **Step 5: relatório** ao Arthur com as capturas e o que ainda depende do console. Não juntar branches nem publicar no GitHub sem o OK dele (spec, seção 10).
