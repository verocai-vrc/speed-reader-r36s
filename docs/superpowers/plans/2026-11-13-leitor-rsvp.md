# Leitor RSVP para R36S: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Um leitor RSVP em LÖVE 11.4 para o R36S (ArkOS), com ritmo idêntico ao RSVP Nano, lendo EPUB, TXT e .rsvp, aberto pelo sistema "Livros" do EmulationStation e pelo atalho em Ports.

**Architecture:** São módulos Lua puros: UTF-8/Unicode, ritmo, modelo de livro, formatos, zip, persistência, sessão e entrada. Todos são testados com `luajit` no PC. Por cima deles fica uma camada de telas no LÖVE (biblioteca, leitura, página, capítulos, ajustes e mensagem). Um harness C++ compila o `ReadingLoop.cpp` original do Nano e gera o gabarito de durações que a versão Lua tem que reproduzir exatamente. Os lançadores em shell e o registro idempotente no `es_systems.cfg` fazem a integração com o ArkOS.

**Tech Stack:** LuaJIT 2.1 (semântica do Lua 5.1, com FFI), LÖVE 11.4 no console e 11.5 no PC, zlib via FFI (`libz.so.1`), g++ 15 (gnu++23) para o harness, bash.

**Spec:** `docs/2026-11-13-leitor-rsvp-design.md`

## Global Constraints

- O código Lua roda em **LuaJIT 2.1**: nada de `//`, da biblioteca `utf8`, de inteiros nativos de 5.3 nem de `goto` dependente de 5.2. A divisão inteira é `math.floor(a / b)`.
- Durações em **ms inteiros**, iguais ao C++: `math.floor(60000 / wpm)` e `math.floor(percent * delayMs / 100)`.
- WPM entre **10 e 1000**, padrão **300**. Atrasos `longWordDelayMs`, `complexWordDelayMs` e `punctuationDelayMs` entre **0 e 600**, passo de **50**, padrão **200**.
- Tela de **640×480**. Interface em português.
- Raiz dos livros: `<raiz>/books/`, onde `<raiz>` é `/roms` ou `/roms2`, derivada do caminho do app. O app fica em `<raiz>/ports/leitor-rsvp/` e o estado em `<raiz>/ports/leitor-rsvp/dados/`.
- Nunca ler um EPUB inteiro para a memória: o zip é lido por seek, e só as entradas de texto (`.html`, `.xhtml`, `.htm`, `.xml`, `.opf`, `.ncx`) são descompactadas.
- Gravações em disco são atômicas (temporário e depois `os.rename`).
- Nada de `perfmax`. O lançador chama `sudo perfnorm` quando existir.
- Cores: o tema "escuro" é `themes/night.toml` do Nano (fundo `#000000`, texto `#FF9C00`, foco `#FF5000`, guia `#7A4A00`, apagado `#5F3A00`, trilha `#4F3000`). O tema "claro" é `themes/light.toml` (fundo `#FFFFFF`, texto `#000000`, foco `#FF0000`, guia `#777777`, apagado `#6B6B6B`, trilha `#D0D0D0`).
- Âncora padrão em **35%** da largura (o Nano usa de 30 a 40%), ajustável de 25 a 50 em passos de 5. Esta é uma correção minha ao design, que dizia 50%: com 50%, palavras longas saem da tela de 640 px. Palavras que ainda não cabem são desenhadas com a fonte reduzida até caberem.
- Commits sem nenhuma linha de atribuição (regra do `CLAUDE.md` do usuário).

## Review Focus

1. **Nomes de arquivo com espaço, acento, parênteses e apóstrofo** (como os livros da área de trabalho), passados pelo `%ROM%` do ES e pelo `io.popen`. Esperado: abrem normalmente. Teste: `fsutil.shellQuote` com `'` e espaços (Task 7) e um teste de lançador com um nome real (Task 12).
2. **EPUB enorme e escaneado** (335 MB, 1170 entradas, um `<p>` por página): abre sem estourar a memória, mostra o progresso enquanto prepara e reabre rápido pelo cache. Teste: o leitor de zip lê uma entrada sem carregar o arquivo (Task 4), e um teste de cache de ida e volta com 300 mil palavras (Task 7).
3. **Arquivo inválido**: EPUB sem OPF, EPUB com DRM (`META-INF/encryption.xml` cifrando conteúdo), TXT vazio, binário qualquer. Esperado: uma mensagem em português, sem crash. Teste: `loader.open` devolve `nil, msg` em cada caso (Task 6).
4. **Desligar no botão no meio de uma gravação**: um `.tmp` órfão ou um arquivo de progresso corrompido valem como ausentes. Teste na Task 7.
5. **L2/R2 chegando como eixo** (`triggerleft`/`triggerright`) e ruído do analógico: um disparo por aperto, com histerese de 0,6 para pressionar e 0,3 para soltar. Teste na Task 9.

---

## Estrutura de arquivos

Repositório git novo em `leitor-rsvp/` (dentro da pasta do projeto):

```
leitor-rsvp/
  app/                         # copiado para <raiz>/ports/leitor-rsvp/
    conf.lua  main.lua
    lib/utf8util.lua  lib/unicode.lua  lib/pacing.lua  lib/tokenizer.lua
    lib/book.lua  lib/bookbuilder.lua  lib/normalize.lua
    lib/inflate.lua  lib/zip.lua
    lib/formats/txt.lua  lib/formats/rsvpfile.lua  lib/formats/xhtml.lua  lib/formats/epub.lua
    lib/loader.lua  lib/fsutil.lua  lib/store.lua  lib/library.lua
    lib/session.lua  lib/input.lua  lib/registro.lua  lib/paths.lua
    ui/app.lua  ui/theme.lua  ui/draw.lua  ui/library_screen.lua  ui/reader_screen.lua
    ui/page_screen.lua  ui/chapters_screen.lua  ui/settings_screen.lua  ui/message_screen.lua
    ui/loading_screen.lua
    fontes/  (AtkinsonHyperlegible-Regular.ttf, Literata-Regular.ttf, OpenDyslexic-Regular.ttf + OFL)
    tema-es/books/theme.xml  tema-es/_art/posters/books.jpg  tema-es/_art/controllers/books.png
    exemplo/Bem-vindo ao Leitor RSVP.txt
    abrir.sh  saida.gptk
  ports/Leitor RSVP.sh
  parity/harness.cpp  parity/build.sh  parity/corpus.txt  parity/expected.tsv
  tests/run.lua  tests/test_*.lua  tests/fixtures/...
  tools/screenshot.sh  instalar-no-cartao.sh  .gitignore
```

---

### Task 0: Ferramentas e esqueleto do repositório

**Files:** Create `leitor-rsvp/.gitignore`, `leitor-rsvp/tests/run.lua`, `leitor-rsvp/tests/test_smoke.lua`, `leitor-rsvp/tools/env.sh`

- [ ] **Step 1:** Baixar com `apt-get download` os pacotes `luajit`, `love`, `libmodplug1` e `libopenal1` (e as dependências que faltarem a esses dois) para `leitor-rsvp/.ferramentas/debs/` e extrair com `dpkg -x` para `.ferramentas/root/`. `tools/env.sh` exporta `PATH` e `LD_LIBRARY_PATH` para `.ferramentas/root`. Verificar com `source tools/env.sh && luajit -v && love --version`, que deve mostrar "LuaJIT 2.1" e "LOVE 11.5".
- [ ] **Step 2:** `tests/run.lua` define `package.path` para `app/?.lua` e `app/lib/?.lua`, carrega cada `tests/test_*.lua` (ou os passados em `arg`), cada um retornando `{nome = function() ... end}`, e expõe `eq(a, b, msg)`, `ok(v, msg)` e `fails(fn)`. Imprime `N ok, M falhas` e termina com código ≠ 0 se houver falha.
- [ ] **Step 3:** `test_smoke.lua`: `eq(1 + 1, 2)`. Rodar `luajit tests/run.lua`; esperado: `1 ok, 0 falhas`.
- [ ] **Step 4:** `git init`. `.gitignore`: `.ferramentas/`, `app/dados/`, `*.tmp`. Commit "chore: esqueleto do leitor e executor de testes".

### Task 1: UTF-8 e classificação Unicode

**Files:** Create `app/lib/utf8util.lua`, `app/lib/unicode.lua`, `tests/test_unicode.lua`

**Interfaces:**
- Produces:
  - `utf8util.iter(s) -> iterator (bytePos:int, cp:int)`, em que um byte inválido vira `cp = 0xFFFD` e avança 1 byte;
  - `utf8util.encode(cp) -> string`;
  - `utf8util.isValid(s) -> boolean`;
  - `utf8util.fromCp1252(s) -> string`;
  - `utf8util.lastStart(s) -> int` (índice 1-based do início do último codepoint);
  - `utf8util.len(s) -> int`.
- Produces: `unicode.isLetter(cp)`, `isDigit(cp)`, `isWordCharacter(cp)`, `isUppercaseLetter(cp)`, `isLowercaseLetter(cp)`, `isVowel(cp)` (todos `-> boolean`) e `toLowercase(cp) -> int`. São portes literais das funções homônimas de `rsvpnano/src/text/UnicodeText.h`, no mínimo para U+0000–U+024F e para as faixas que essas funções tratam explicitamente.

- [ ] **Step 1: Testes**
```lua
eq(utf8util.len("inexplicável"), 12)
eq(utf8util.fromCp1252("\233\231\227o"), "éção")      -- é ç ã o
eq(utf8util.fromCp1252("\147aspas\148"), "“aspas”")
ok(not utf8util.isValid("\233"))
ok(unicode.isVowel(0xE1)) ; ok(unicode.isLetter(0xE7)) ; ok(not unicode.isLetter(0x2D))
eq(unicode.toLowercase(0xC9), 0xE9) ; ok(unicode.isUppercaseLetter(0xC7))
ok(unicode.isWordCharacter(string.byte("7")))
```
- [ ] **Step 2:** Rodar `luajit tests/run.lua tests/test_unicode.lua`; esperado: FAIL (módulo inexistente).
- [ ] **Step 3:** Implementar os dois módulos. A tabela CP1252 para 0x80–0x9F é a padrão do Windows-1252; os outros bytes mapeiam igual ao Latin-1.
- [ ] **Step 4:** Rodar; esperado: PASS.
- [ ] **Step 5:** Commit "feat: utf-8, cp1252 e classificação unicode".

### Task 2: Gabarito de paridade (C++ do Nano)

**Files:** Create `parity/harness.cpp`, `parity/build.sh`, `parity/corpus.txt`, `parity/expected.tsv` (gerado)

**Interfaces:**
- Produces: `parity/expected.tsv` com as linhas `D\t<cfg>\t<idx>\t<duração>` para as durações, `W\t<wpm_ini>\t<delta>\t<wpm_fim>` para o `adjustWpm` e `S\t<idx>\t<0|1>` para o `wordEndsSentence` (via `ReadingLoop::currentWordEndsSentence`). `cfg` é `wpm,long,complex,punct`.

- [ ] **Step 1:** `corpus.txt`, com cerca de 400 palavras em PT e EN, uma linha de texto corrido. Precisa incluir:
  - `Sr.`, `Dr.`, `e.g.`, `U.S.A.`, `etc.`, `i.e.`;
  - números (`1999`, `3,14`, `A4`), `CAIXA-ALTA`, `bem-estar`, `guarda-chuva`, `www.exemplo.com`, `C++`, `a/b`;
  - reticências `...` e `…`, travessão `—`, `;`, `:`, `!`, `?`, aspas finais `fim.”` e `(nota).`;
  - acentos (`inexplicável`, `pão`, `coração`) e uma palavra de 25 letras;
  - um `-` isolado de diálogo e um trecho de página escaneada da Guerra dos Tronos.
- [ ] **Step 2:** `harness.cpp` monta `ReadingSession` + `settings::ReadingSettings` como `test/test_pacing/test_main.cpp::makeReader`. Tokeniza o corpus com `RsvpTokenizer` (o mesmo usado pelo Nano). Para cada cfg em {`100,200,200,200`, `300,200,200,200`, `600,200,200,200`, `300,0,0,0`, `450,600,50,350`}, chama `ReadingLoop::seekTo(r, i)` e `currentWordDurationMs`. Para o `adjustWpm`, percorre as sequências a partir de 10, 90, 95, 100, 105, 290 e 1000, com delta +1 e −1, 5 passos cada. Também imprime `T\t<idx>\t<palavra>` com os tokens.
- [ ] **Step 3:** `build.sh` compila `g++ -std=gnu++23 -O1 -I$NANO/src -I$NANO/test/support harness.cpp $NANO/src/reader/ReadingLoop.cpp $NANO/src/text/RsvpTokenizer.cpp` (mais o que faltar no link, adicionado sob demanda a partir da lista `native_test`) e grava `expected.tsv`. `NANO="/home/arthur/Documents/esp32 rsvp nano/rsvpnano"`.
- [ ] **Step 4:** Rodar `bash parity/build.sh`; esperado: `expected.tsv` com linhas D, W, S e T e duração 200 para `a` em `300,200,200,200`.
- [ ] **Step 5:** Commit "test: gabarito de paridade gerado do ReadingLoop do Nano".

### Task 3: Tokenizador e motor de ritmo

**Files:** Create `app/lib/tokenizer.lua`, `app/lib/pacing.lua`, `tests/test_pacing.lua`, `tests/test_parity.lua`

**Interfaces:**
- Consumes: `utf8util` e `unicode` (Task 1).
- Produces:
  - `tokenizer.split(text) -> {string}`, porte de `src/text/RsvpTokenizer.{h,cpp}`;
  - `pacing.DEFAULTS = {wpm=300, longWordDelayMs=200, complexWordDelayMs=200, punctuationDelayMs=200}`;
  - `pacing.wordDurationMs(word, nextWord|nil, s) -> int`;
  - `pacing.adjustWpm(wpm, delta) -> int`;
  - `pacing.endsSentence(word, nextWord|nil) -> boolean`;
  - `pacing.startsWithLowercase(word) -> boolean`;
  - `pacing.focusOffset(word) -> int|nil` (índice 1-based do byte inicial do codepoint de foco; `nil` para palavra vazia);
  - `pacing.clampDelay(v) -> int` (0..600, arredonda para múltiplo de 50).

- [ ] **Step 1: Testes**
  - casos fixos de `test/test_pacing` do Nano: `wordDurationMs("a","b",{wpm=300,...}) == 200`;
  - `adjustWpm(300,1) == 325`, `adjustWpm(100,1) == 125`, `adjustWpm(95,1) == 100`, `adjustWpm(90,1) == 100`, `adjustWpm(100,-1) == 90`, `adjustWpm(105,-1) == 100`, `adjustWpm(10,-1) == 10`, `adjustWpm(1000,1) == 1000`;
  - `focusOffset("inexplicável") == 3`, `focusOffset("a") == 1`, `focusOffset("") == nil`, `focusOffset("“Olá") == 5` (o foco ignora a aspa);
  - `test_parity.lua`: para cada linha D, W e S de `parity/expected.tsv`, o valor Lua é igual. Para T, `tokenizer.split(corpus)[idx+1] == palavra`.
- [ ] **Step 2:** Rodar; esperado: FAIL.
- [ ] **Step 3:** Implementar o porte de `ReadingLoop.cpp` linhas 413–818: as constantes da spec 7.6, `approximateSyllableGroupCount`, `connectorCount`, `trailingRhythmCodepoint` (com o mapeamento de pontuação CJK de largura total), `endsWithEllipsis`, `isDottedInitialism` e `looksLikeAbbreviation` com a mesma lista. O `focusOffset` porta `ReaderScreen::focusOffset` e `focusOrdinal`.
- [ ] **Step 4:** Rodar `luajit tests/run.lua tests/test_pacing.lua tests/test_parity.lua`; esperado: PASS, com 0 divergências.
- [ ] **Step 5:** Commit "feat: motor de ritmo com paridade exata com o RSVP Nano".

### Task 4: Zip por seek e inflate via zlib

**Files:** Create `app/lib/inflate.lua`, `app/lib/zip.lua`, `tests/test_zip.lua`, `tests/fixtures/mini.epub` (gerado com `zip` no PC a partir de `tests/fixtures/epub3-src/`)

**Interfaces:**
- Produces:
  - `inflate.raw(compressed, expectedSize) -> string|nil, err`, via `ffi.load("libz.so.1")` (`inflateInit2_` com windowBits −15), com fallback para `love.data.decompress("string","deflate",…)`;
  - `zip.open(path) -> Archive|nil, err`, que lê o EOCD (busca nos últimos 65.557 bytes) e o diretório central, com suporte a ZIP64 no EOCD;
  - `Archive:list() -> {name}`, `Archive:has(name) -> boolean`;
  - `Archive:read(name) -> string|nil, err` (método 0 ou 8; cabeçalho local por seek; nomes comparados sem diferenciar caixa como fallback);
  - `Archive:close()`.

- [ ] **Step 1: Testes**
  - `zip.open(fixture):read("mimetype") == "application/epub+zip"`;
  - lê `OEBPS/cap1.xhtml` igual ao arquivo-fonte;
  - `zip.open("tests/fixtures/nao-existe.epub") == nil`;
  - abre o maior livro da área de trabalho, se existir, lê `META-INF/container.xml`, e o uso de memória do Lua (`collectgarbage("count")`) cresce menos de 20 MB.
- [ ] **Step 2:** Rodar; esperado: FAIL.
- [ ] **Step 3:** Implementar.
- [ ] **Step 4:** Rodar; esperado: PASS.
- [ ] **Step 5:** Commit "feat: leitor de zip por seek com inflate via zlib".

### Task 5: Modelo de livro, normalização, TXT e .rsvp

**Files:** Create `app/lib/book.lua`, `app/lib/bookbuilder.lua`, `app/lib/normalize.lua`, `app/lib/formats/txt.lua`, `app/lib/formats/rsvpfile.lua`, `tests/test_book.lua`, `tests/test_txt.lua`, `tests/test_rsvpfile.lua`, fixtures `tests/fixtures/{utf8-bom.txt, cp1252.txt, capitulos.txt}` e as cópias de `companion/testdata/conversion/*.rsvp`.

**Interfaces:**
- Produces:
  - `bookbuilder.new() -> B`, com `B:paragraph(text)`, `B:chapter(title)` e `B:build{title=, author=} -> Book`. Parágrafos vazios são ignorados; um capítulo sem palavras depois dele é descartado.
  - `Book`: campos `title`, `author`, `words` ({string}, 1-based), `paraStarts` ({int}, crescente, começa em 1) e `chapters` ({{title=string, first=int}}).
  - Métodos de `Book`: `count()`, `paragraphOf(i) -> p`, `paragraphRange(p) -> first, last`, `chapterOf(i) -> c|nil`, `sentenceStart(i)`, `nextSentence(i)`, `prevSentence(i)` (semântica de `ReadingLoop::skipSentence` e `rewindSentence` do Nano) e `paragraphText(p) -> string`.
  - `normalize.text(s) -> string`: espaços colapsados, NBSP vira espaço, hífen suave (U+00AD) removido, zero-width removido, e as transformações de `TextNormalizer.cpp` que se apliquem ao latim.
  - `txt.parse(bytes, name) -> Book`. O título é o nome do arquivo sem extensão. Os capítulos seguem a spec 7.5 mais `Capítulo`, `CAPÍTULO`, `Parte` e `Livro` com fronteira.
  - `rsvpfile.parse(bytes, name) -> Book`.

- [ ] **Step 1: Testes**
  - `test_book.lua`: livro "Um dois. Três quatro! Cinco." → `nextSentence(1) == 3`, `prevSentence(4) == 3`, `paragraphOf` e `chapterOf` com dois capítulos.
  - `test_txt.lua`: CP1252 decodificado (`"coração"` presente); BOM removido; `capitulos.txt` com "Capítulo 1" e "Capítulo 2" gera dois capítulos com `first` correto; TXT vazio gera `count() == 0`.
  - `test_rsvpfile.lua`: em `basic-markdown-expected.rsvp`, `title == "Basic Markdown Extension Vector"`, o primeiro capítulo é "Chapter Markdown Extension" e `@para` gera um novo parágrafo.
- [ ] **Step 2:** Rodar; esperado: FAIL.
- [ ] **Step 3:** Implementar.
- [ ] **Step 4:** Rodar; esperado: PASS.
- [ ] **Step 5:** Commit "feat: modelo de livro, TXT e .rsvp".

### Task 6: XHTML, EPUB e loader

**Files:** Create `app/lib/formats/xhtml.lua`, `app/lib/formats/epub.lua`, `app/lib/loader.lua`, `tests/test_epub.lua`, fixtures `tests/fixtures/epub3-src/` (com `nav.xhtml`), `tests/fixtures/epub2-src/` (com `toc.ncx`) e `tests/fixtures/drm-src/` (com `META-INF/encryption.xml` cifrando um `.xhtml`).

**Interfaces:**
- Consumes: `zip` (Task 4) e `bookbuilder` (Task 5).
- Produces:
  - `xhtml.blocks(s) -> {{text=string, heading=int|nil}}`: ignora `head`, `script` e `style`; `p`, `div`, `li`, `blockquote`, `h1`–`h6` e `br` delimitam blocos; decodifica entidades (`&amp; &lt; &gt; &quot; &apos; &nbsp; &mdash; &ndash; &hellip; &laquo; &raquo; &ldquo; &rdquo; &lsquo; &rsquo;`, mais as numéricas decimais e hexadecimais).
  - `epub.parse(archive, name, onProgress) -> Book|nil, err`: container → OPF (`dc:title`, `dc:creator`, manifest, spine); TOC do `nav.xhtml` ou do `toc.ncx` mapeado para o href sem âncora. Os capítulos começam no primeiro bloco do item do spine. Se todos os títulos casarem `^Page %d+$`, viram "Página N". `onProgress(fração)` é chamado a cada item do spine. Com DRM, devolve `nil, "Este livro tem DRM e não pode ser aberto."`.
  - `loader.open(path, onProgress) -> Book|nil, msgPT`: escolhe o formato pela extensão (sem diferenciar caixa) e dá mensagens em PT para formato não suportado, arquivo ilegível ou livro sem texto ("Não encontrei texto neste livro.").

- [ ] **Step 1: Testes**
  - EPUB3: título, autor, 2 capítulos com os títulos do nav, a primeira palavra certa, `&mdash;` decodificado;
  - EPUB2: capítulos pelo `toc.ncx`;
  - DRM: devolve `nil` e a mensagem;
  - `loader.open("x.pdf") == nil`;
  - opcional, se a área de trabalho tiver os livros: "O Mito de Sisifo" abre com mais de 10 mil palavras; "1 - A Guerra dos Tronos" abre, o capítulo 1 se chama "Página 1" e `count() > 200000`.
- [ ] **Step 2:** Rodar; esperado: FAIL.
- [ ] **Step 3:** Implementar, usando `string.find`/`gsub` com padrões e sem parser XML completo.
- [ ] **Step 4:** Rodar; esperado: PASS.
- [ ] **Step 5:** Commit "feat: EPUB 2/3 com TOC, detecção de DRM e loader".

### Task 7: Sistema de arquivos, persistência e cache

**Files:** Create `app/lib/fsutil.lua`, `app/lib/store.lua`, `app/lib/library.lua`, `tests/test_store.lua`

**Interfaces:**
- Produces:
  - `fsutil.shellQuote(s) -> string`;
  - `fsutil.list(dir) -> {name}` (via `io.popen("ls -1A " .. quote)`);
  - `fsutil.mkdirp(dir)`, `fsutil.size(path) -> int|nil`, `fsutil.exists(path)`, `fsutil.readAll(path) -> string|nil` e `fsutil.writeAtomic(path, content) -> boolean`.
  - `store.new(dataDir) -> Store`:
    - `loadConfig() -> cfg`, com os padrões `{wpm=300, longWordDelayMs=200, complexWordDelayMs=200, punctuationDelayMs=200, fontSize=56, font="atkinson", theme="escuro", anchor=35, focusHighlight=true, lastBook=nil}`;
    - `saveConfig(cfg)`;
    - `key(relPath, size) -> string` (nome de arquivo seguro: hash FNV-1a de 32 bits em hexadecimal, mais o tamanho);
    - `loadProgress(key) -> {index=int, wpm=int, lastRead=int, title=string, count=int}|nil` e `saveProgress(key, p)`;
    - `loadBook(key) -> Book|nil` e `saveBook(key, book)`, no formato texto `LRSVP1` (cabeçalho com título, autor e as listas de parágrafos e capítulos; depois uma palavra por linha). **Nunca** gravar como literal de tabela Lua, porque o LuaJIT tem limite de constantes.
  - A config e o progresso são serializados como `chave=valor` por linha, com os valores escapados.
  - `library.scan(booksDir, store) -> {{path, rel, title, ext, progress=0..1|nil, lastRead=int|nil}}`, só com as extensões `.epub`, `.txt` e `.rsvp`, ordenado por `lastRead` decrescente e depois pelo título.

- [ ] **Step 1: Testes**
  - `shellQuote("a'b c")` é seguro: `io.popen("printf %s " .. q):read("*a") == "a'b c"`;
  - ida e volta de config e de progresso;
  - um `progresso.tmp` órfão é ignorado;
  - um arquivo de progresso corrompido devolve `nil`;
  - o cache de um livro sintético com 300 mil palavras e 3 capítulos faz ida e volta idêntica, e o `loadBook` leva menos de 1,5 s no PC;
  - `library.scan` num diretório temporário com `b.txt`, `a.epub` e `x.pdf` lista dois itens.
- [ ] **Step 2:** Rodar; esperado: FAIL.
- [ ] **Step 3:** Implementar.
- [ ] **Step 4:** Rodar; esperado: PASS.
- [ ] **Step 5:** Commit "feat: persistência atômica, cache de livro e biblioteca".

### Task 8: Sessão de leitura

**Files:** Create `app/lib/session.lua`, `tests/test_session.lua`

**Interfaces:**
- Consumes: `Book`, `pacing`.
- Produces: `session.new(book, cfg, startIndex) -> S`, com:
  - controle: `S:play(now)`, `S:pause(now)`, `S:toggle(now)`, `S:playing() -> boolean`, `S:update(now) -> boolean (mudou)`;
  - posição: `S:index() -> int`, `S:word() -> string`, `S:seek(i)`, `S:sentence(dir)`, `S:paragraph(dir)`, `S:chapter(dir)`;
  - velocidade: `S:adjustWpm(delta)`;
  - progresso: `S:progress() -> 0..1`, `S:remainingMs() -> int` (palavras restantes × `floor(60000/wpm)`);
  - gravação: `S:dirty() -> boolean`, `S:shouldSave(now) -> boolean` e `S:saved(now)`.
- O `update` porta `ReadingLoop::update`: avança enquanto `now - lastAdvance >= duração`, somando a duração ao `lastAdvance`. Se ficar mais de 4 palavras atrasado, alinha `lastAdvance = now`. No fim do livro, pausa. `shouldSave` é verdadeiro se `dirty` e (pausado, ou 10.000 ms desde a última gravação, ou mudou de capítulo).

- [ ] **Step 1: Testes**
  - com relógio simulado a 300 wpm e "a b c", depois de `play(0)`, `update(199)` mantém o índice 1, `update(200)` vai para 2 e `update(400)` vai para 3;
  - um salto de relógio de 10 s avança no máximo 4 palavras;
  - `paragraph(1)` cai no início do próximo parágrafo;
  - `remainingMs` a 300 wpm com 10 palavras restantes é 2000;
  - `shouldSave` dispara aos 10 s.
- [ ] **Step 2:** Rodar; esperado: FAIL.
- [ ] **Step 3:** Implementar.
- [ ] **Step 4:** Rodar; esperado: PASS.
- [ ] **Step 5:** Commit "feat: sessão de leitura com catch-up do Nano".

### Task 9: Entrada (controle e teclado)

**Files:** Create `app/lib/input.lua`, `tests/test_input.lua`

**Interfaces:**
- Produces: `input.new{delay=350, interval=90} -> I`, com:
  - eventos: `I:gamepadPressed(btn, now)`, `I:gamepadReleased(btn, now)`, `I:gamepadAxis(axis, value, now)`, `I:keyPressed(key, now)` e `I:keyReleased(key, now)`;
  - leitura: `I:poll(now) -> {{name=string, rep=boolean}}`.
- Nomes lógicos: `a b x y up down left right l1 r1 l2 r2 start select quit`.
- Mapeamento do gamepad do LÖVE: `a b x y`; `dpup`/`dpdown`/`dpleft`/`dpright` viram `up`/`down`/`left`/`right`; `leftshoulder`/`rightshoulder` viram `l1`/`r1`; `back` vira `select`; `start` vira `start`. O analógico esquerdo vira direcional com histerese de 0,6/0,3. Os eixos `triggerleft`/`triggerright` viram `l2`/`r2` com a mesma histerese.
- Mapeamento do teclado: setas; espaço → `a`; esc ou backspace → `b`; tab → `x`; c → `y`; enter → `start`; pageup/pagedown → `l1`/`r1`; home/end → `l2`/`r2`; F1 → `select`.
- Repetição só para `up down left right l1 r1`. `select` seguido de `start` em até 500 ms, ou os dois juntos, gera `quit`.

- [ ] **Step 1: Testes**
  - pressionar e soltar `dpup` gera um `up` com `rep == false`;
  - segurar `left` por 350 + 90 + 90 ms gera 1 + 2 eventos com `rep == true`;
  - eixo `triggerleft` em 0,7 → 0,65 → 0,2 → 0,8 gera exatamente dois `l2`;
  - `back` e `start` juntos geram `quit`.
- [ ] **Step 2:** Rodar; esperado: FAIL.
- [ ] **Step 3:** Implementar.
- [ ] **Step 4:** Rodar; esperado: PASS.
- [ ] **Step 5:** Commit "feat: entrada com repetição, gatilhos como eixo e saída".

### Task 10: Registro no EmulationStation e tema

**Files:** Create `app/lib/registro.lua`, `app/lib/paths.lua`, `app/tema-es/books/theme.xml`, `app/tema-es/_art/posters/books.jpg`, `app/tema-es/_art/controllers/books.png`, `tests/test_registro.lua`, `tests/fixtures/es_systems.cfg` (cópia do cartão, montado só para leitura) e `tools/poster.py`.

**Interfaces:**
- Produces:
  - `paths.detect(appDir) -> {root="/roms", app=appDir, books=root.."/books", data=appDir.."/dados", esSystems="/etc/emulationstation/es_systems.cfg", esSettings=HOME.."/.emulationstation/es_settings.cfg", themesDirs={root.."/themes", "/etc/emulationstation/themes"}}`;
  - `registro.has(xml) -> boolean` (procura `<name>%s*books%s*</name>`);
  - `registro.entry(paths) -> string`, o bloco da spec 7.3 com o caminho real de `abrir.sh`;
  - `registro.insert(xml, entry) -> newXml|nil, err`: insere antes do último `</systemList>`; falha se não houver exatamente um `</systemList>` ou se o resultado não tiver o bloco;
  - `registro.remove(xml) -> newXml, removed:boolean`;
  - `registro.activeTheme(settingsXml) -> string|nil`;
  - `registro.ensure(paths, run) -> {changed=boolean, msgs={string}}`, em que `run(cmd) -> ok` executa com `os.execute`. Faz o backup `es_systems.cfg.antes-leitor-rsvp` com `sudo cp -n`, grava num temporário em `/tmp` e depois `sudo cp`, cria o diretório de livros com o exemplo e copia `tema-es/` para o tema ativo se faltar;
  - `registro.uninstall(paths, run) -> boolean`.
- O `theme.xml` segue o `videos/theme.xml` do epicnoir, com `nameLabel` "Livros", `sys_line2` "Livros", `shortdescription` "Leitura rápida RSVP" e `longdescription` "Leitor RSVP: uma palavra por vez, no seu ritmo. Formatos: .epub .txt .rsvp". O pôster tem o mesmo tamanho de `_art/posters/videos.jpg`: fundo escuro, a palavra "Livros" com a letra de foco em `#FF5000` e as guias. `tools/poster.py` o gera com Pillow.

- [ ] **Step 1: Testes**
  - `registro.has(fixture) == false`;
  - depois de `insert`, `has == true` e o número de `<system>` aumenta exatamente em 1;
  - um segundo `insert` sobre o resultado não duplica (o chamador usa `has`);
  - `remove(insert(x)) == x`, byte a byte;
  - um XML sem `</systemList>` dá `nil, err`;
  - `activeTheme` da linha `<string name="ThemeSet" value="R36S-theme-epicnoir" />` dá `"R36S-theme-epicnoir"`;
  - `ensure` com um `run` falso e caminhos temporários registra os comandos esperados e é idempotente: na segunda vez, `changed == false`.
- [ ] **Step 2:** Rodar; esperado: FAIL.
- [ ] **Step 3:** Implementar e gerar a arte.
- [ ] **Step 4:** Rodar; esperado: PASS.
- [ ] **Step 5:** Commit "feat: registro idempotente do sistema Livros e tema".

### Task 11: Telas no LÖVE

**Files:** Create `app/conf.lua`, `app/main.lua`, `app/ui/*.lua` (lista na estrutura), `app/fontes/*` (copiados de `rsvpnano/third_party` junto com o `OFL.txt` de cada um), `tools/screenshot.sh`

**Interfaces:**
- Consumes: todos os módulos de `lib/`.
- Produces: o app executável com `love app [livro]`.
  - `conf.lua`: identidade `leitor-rsvp`, janela 640×480, `vsync` ligado, módulos de áudio, física e vídeo desligados.
  - `ui/app.lua` mantém uma pilha de telas com a interface `{enter(), update(now), draw(), button(name, rep, now), leave()}`.
- Comportamento por tela (a spec 7.7 é a fonte):
  - **Carregando:** roda `loader.open` dentro de uma corrotina, retomada até 25 ms por quadro, com a barra "Preparando livro… N%". Usa o cache se existir e grava o cache ao final.
  - **Leitura:** a palavra é desenhada com o centro da letra de foco na âncora (35% da largura). Se a palavra passar de 600 px, a fonte é reduzida em passos de 8 px até caber. As guias verticais ficam acima e abaixo. O topo mostra título · capítulo, bateria (`/sys/class/power_supply/battery/capacity`, lida a cada 30 s, oculta se não existir) e hora. O rodapé mostra ppm, a barra de progresso e "faltam XhYY". Pausado, aparece "▶ A para ler" e as palavras anterior e seguinte apagadas. Os botões seguem a tabela da spec 7.7. B grava e volta.
  - **Página:** o parágrafo atual com quebra de linha (`font:getWrap`) e a palavra atual em destaque. ←/→ troca de parágrafo, A volta a ler a partir do destaque (ou do início do parágrafo mostrado), B volta.
  - **Capítulos:** lista com rolagem; ↑/↓ e L1/R1 paginam, A salta, B volta. O capítulo atual vem marcado.
  - **Ajustes:** ↑/↓ escolhe, ←/→ muda: Tamanho da fonte (40..88, passo 8), Fonte (Atkinson Hyperlegible / Literata / OpenDyslexic), Tema (Escuro / Claro), Pausa na pontuação, Palavras longas, Palavras complexas (0..600, passo 50), Posição da letra de foco (25..50%), Destacar letra de foco (Sim / Não), Remover sistema Livros (A abre a confirmação). Grava ao sair com B.
  - **Biblioteca:** "Continuar: <título> (NN%)" no topo, se houver, e depois a lista de `library.scan`. ↑/↓ e L1/R1 paginam, A abre, Start abre ajustes, B sai do app. Com a lista vazia, mostra onde copiar os livros (`EASYROMS/books`).
  - **Mensagem:** texto mais "A: OK".
- Início: com argumento, abre o livro direto; o B na leitura sai do app, voltando ao ES. Sem argumento, roda `registro.ensure` (mostra o aviso de reiniciar o ES se mudou) e abre a biblioteca. O B na leitura volta à biblioteca. `quit` grava e sai em qualquer tela.
- Variáveis de depuração, para testes no PC: `LEITOR_SCREENSHOT=arquivo.png` captura no quadro 30 e sai; `LEITOR_ACOES="a,wait:1500,x"` injeta botões; `LEITOR_ROOT=dir` sobrepõe a raiz; `LEITOR_SEM_REGISTRO=1` pula o registro.
- [ ] **Step 1:** `tools/screenshot.sh <nome> <ações> [livro]` roda o `love` do `.ferramentas` com `LEITOR_ROOT` temporário (com cópias dos livros da área de trabalho) e grava `shots/<nome>.png`.
- [ ] **Step 2:** Implementar as telas.
- [ ] **Step 3:** Capturar e conferir visualmente:
  - `biblioteca` (lista com 7 livros);
  - `leitura-pausada` e `leitura` (Musashi depois de `a,wait:1200`);
  - `pagina`, `capitulos` e `ajustes`;
  - `tema-claro`;
  - `palavra-longa` (corpus com 25 letras);
  - `guerra-dos-tronos` (abertura do EPUB grande, primeira e segunda vez, anotando os tempos).
  
  Esperado: nada cortado em 640×480, acentos certos e a letra de foco na âncora.
- [ ] **Step 4:** `luajit tests/run.lua` (toda a suíte); esperado: 0 falhas.
- [ ] **Step 5:** Commit "feat: telas do leitor no LÖVE".

### Task 12: Lançadores, exemplo e instalador do cartão

**Files:** Create `app/abrir.sh`, `app/saida.gptk`, `ports/Leitor RSVP.sh`, `app/exemplo/Bem-vindo ao Leitor RSVP.txt`, `instalar-no-cartao.sh`, `tests/test_launch.sh`

**Interfaces:**
- **`abrir.sh`** (bash):
  - `APPDIR` vem do próprio caminho, e `ROOT` de `/$(echo "$APPDIR" | cut -d/ -f2)`;
  - acha o LÖVE em `/opt/love2d/love` ou em `command -v love` (se não achar, escreve o erro em `/dev/tty1` e sai com 1);
  - exporta `LD_LIBRARY_PATH=/opt/love2d/lib:$LD_LIBRARY_PATH` e `SDL_GAMECONTROLLERCONFIG_FILE=/opt/love2d/gamecontrollerdb.txt`;
  - roda `sudo perfnorm` se existir e `sudo chmod 666 /dev/uinput`;
  - inicia `/opt/love2d/gptokeyb -1 "love" -c "$APPDIR/saida.gptk" &`;
  - roda `"$LOVE" "$APPDIR" "$@"`, com o log em `$APPDIR/dados/log.txt`;
  - mata o `gptokeyb` ao sair.
- **`saida.gptk`:** só comentários (nenhuma tecla mapeada; a combinação Select+Start do `gptokeyb` encerra o `love`).
- **`ports/Leitor RSVP.sh`:** `exec bash "$(dirname "$0")/leitor-rsvp/abrir.sh"`.
- **Livro de exemplo:** texto original em português, com cerca de 600 palavras, em 3 capítulos ("Capítulo 1: Como funciona", "Capítulo 2: Os botões", "Capítulo 3: Seus livros"). Explica o RSVP, a tabela de botões e onde copiar livros.
- **`instalar-no-cartao.sh [--sem-backup]`:**
  - recusa rodar se não existir `cartao-fabrica/*.img.zst.sha256` (a menos que receba `--sem-backup`);
  - acha a EASYROMS por rótulo (`lsblk -no PATH,LABEL`) e a monta com `udisksctl` (rw) se não estiver montada;
  - copia `app/` para `EASYROMS/ports/leitor-rsvp/` com `rsync -a --delete --exclude dados/` e `ports/Leitor RSVP.sh` para `EASYROMS/ports/`;
  - cria `EASYROMS/books/` e copia o exemplo se não estiver lá;
  - com `--livros DIR`, copia os `.epub`, `.txt` e `.rsvp` de DIR;
  - roda `sync` e verifica com `diff -rq`;
  - não toca na partição root.
- [ ] **Step 1:** `tests/test_launch.sh` roda `abrir.sh` com um `love` falso (um script que grava os argumentos), um livro chamado `O Mito (de) Sisifo - d'Camus.epub` e `ROOT` temporário. Esperado: o `love` falso recebe exatamente `APPDIR` e o caminho do livro.
- [ ] **Step 2:** Implementar.
- [ ] **Step 3:** Rodar `bash tests/test_launch.sh`; esperado: "lançador ok". Rodar `bash instalar-no-cartao.sh --destino /tmp/x` (modo de teste, num diretório); esperado: a árvore certa e um `diff` vazio.
- [ ] **Step 4:** Commit "feat: lançadores, livro de exemplo e instalador".

### Task 13: Instalar no cartão e checar no console (com o Arthur)

- [ ] **Step 1:** Confirmar que o backup terminou: o `.img.zst` e o `.sha256` existem e `zstd -t` passa.
- [ ] **Step 2:** Rodar `bash instalar-no-cartao.sh --livros ~/Desktop`; esperado: a cópia verificada. A EASYROMS tem 7,5 GB livres e os livros somam cerca de 700 MB.
- [ ] **Step 3:** O Arthur liga o console, abre Ports → Leitor RSVP (o registro roda e avisa para reiniciar o ES), reinicia o ES e confere "Livros". Depois confere os critérios de aceite da spec 8.4.
