# Rodada 2 (leitor do dia a dia): plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** transformar o Leitor RSVP no leitor do dia a dia do Arthur (substituto do Kindle), com as 29 melhorias do
brainstorm da rodada 2.

**Architecture:** o fluxo de palavras continua o mesmo; itálico e notas viajam como caracteres de uso privado que o
`bookbuilder` tira antes de a palavra existir. Tudo o que é novo no ritmo fica na `session` (ppm efetivo, pausas
somadas por fora); a fórmula do Nano não muda. Telas novas seguem a pilha de `ui/app.lua`; dados novos ficam em
`dados/` (o instalador preserva só essa pasta).

**Tech Stack:** Lua 5.1/LuaJIT, LÖVE 11.4 (11.5 no PC), testes com `luajit tests/run.lua`.

**Spec:** `docs/superpowers/specs/2026-11-19-rodada-2-leitor-do-dia-a-dia-design.md`

## Global Constraints

- `tests/test_parity.lua` e `app/lib/pacing.lua` não mudam.
- Livro sem tabela de dados: lista de palavras idêntica à de antes (impressões digitais em
  `/tmp/.../scratchpad/palavras-antes.txt`, conferidas com o script `palavras.lua` no fim).
- Tudo o que o app grava fica em `dados/` (`dados/marcas/`, `dados/capas/`, `dados/estatisticas.txt`).
- Interface em português; commits em português, no estilo `feat:`/`fix:`/`test:`/`docs:`, sem linha de atribuição.
- Livros com direito autoral nunca entram no repositório (nem nomes de arquivo deles nos commits).
- Select+Start continua saindo para o ES.

## Review Focus

1. Livro antigo (cache v2, progresso sem campos novos) abre no lugar certo e a biblioteca não quebra com progresso
   sem `author`/`remainingMs`. → teste em `test_store.lua` (Tarefa 5) e `test_library.lua` (Tarefa 10).
2. Marca invisível vazando para uma palavra, legenda, título de capítulo ou texto de nota. → teste em `test_marks.lua`
   (Tarefa 3) e `test_epub.lua` (Tarefa 5).
3. Select tocado logo antes do Start (saída) cria uma marca indevida. → teste em `test_input.lua` (Tarefa 1).
4. `gamelist.xml` do ES com favoritos e jogos que não são livros perde dados. → teste em `test_gamelist.lua`
   (Tarefa 13).
5. Livro sem capítulos, sem páginas ou sem imagens no menu Navegar (abas vazias, "Ir para" sem páginas). → teste em
   `test_navigate.lua` (Tarefa 8).

---

### Tarefa 1: Entrada — soltar, L3/R3 e Select como modificador

**Files:** Modify `app/lib/input.lua`, `app/ui/app.lua`, `app/main.lua`. Test `tests/test_input.lua`.

**Interfaces — Produces:**
- `I:poll(now)` devolve eventos `{ name, rep, release }`. Nomes novos: `"l3"`, `"r3"`, `"select"` (toque, 500 ms
  depois de soltar, cancelado pelo Start), `"selecthold"` (Select segurado 600 ms sem combinação), `"select+up"`,
  `"select+down"`. Todo botão solto gera `{ name, release = true }` (o Select solto também).
- `App:release(name, now)` chama `top:release(name, now)` se existir. `main.lua` despacha eventos `release`.
- Mapeamento: gamepad `leftstick`→`l3`, `rightstick`→`r3`; teclado `n`→`r3`, `v`→`l3`.

- [ ] Testes: toque no Select → nenhum evento até 500 ms depois de soltar, depois `select`; Select solto e Start em
  300 ms → só `quit`; Select segurado + ↑ → `select+up` e nenhum `up` nem `select`; Select segurado 700 ms → um
  `selecthold`, e ao soltar `{select, release}` sem `select` de toque; soltar A gera `{a, release}`; `rightstick` → `r3`.
- [ ] Rodar `luajit tests/run.lua tests/test_input.lua` e ver falhar; implementar; ver passar; rodar a suíte.
- [ ] Commit `feat: entrada com soltar, L3/R3 e Select como modificador`.

### Tarefa 2: Sessão — início suave, cartão de capítulo, repetir devagar, pausas e contadores

**Files:** Modify `app/lib/session.lua`, `app/lib/store.lua` (só `DEFAULT_CONFIG`). Test `tests/test_session.lua`.

**Interfaces — Produces:**
- Configuração nova (`store.DEFAULT_CONFIG`): `softStart=false`, `chapterCard=true`, `chapterPause=false`,
  `resumeContext=true`, `aButton="alterna"` (`"segurar"`), `longWords="dividir"` (`"diminuir"`),
  `readingTimerMin=0`, `nightTheme=""`, `nightStart=21`, `nightEnd=7`, `esCovers=true`.
- `M.CARD_MS=1500`, `M.SOFT_START_MS=5000`, `M.SOFT_START_FROM=0.8`, `M.SLOW_FACTOR=0.75`,
  `M.RESUME_CONTEXT_MS=120000`.
- `S:duration()` usa o ppm efetivo (início suave pela hora em que a palavra começou, `self.last`; repetição lenta)
  em `pacing.wordDurationMs` e soma `CARD_MS` quando `self.cardFor == self.i`.
- `S:cardChapter(now)` → índice do capítulo cujo cartão está na tela, ou nil; `S:pausedAtChapter()`.
- `S:replaySlow(now)`; `S:isSlow()`.
- `S:requestPause(now, mode)` aceita `"paragrafo"` (para quando a próxima palavra abre parágrafo).
- `S:play(now)` com `resumeContext` e pausa ≥ `RESUME_CONTEXT_MS` volta ao início da frase; `S:pause(now)` anota
  `pausedAt`; `S:pausedFor(now)` → ms (math.huge se nunca leu nesta sessão).
- `S:takeReadingStats()` → `ms, words` acumulados desde a última chamada (ms só lendo, no máximo 1000 por update).

- [ ] Testes: com todos os ajustes novos desligados, a duração de cada palavra de um parágrafo é exatamente
  `pacing.wordDurationMs`; início suave: a primeira palavra usa ppm `floor(300 × 0,8 + 0,5)` e a de 5 s depois usa 300;
  cartão: ao avançar para o capítulo 2 a duração da 1ª palavra ganha 1500 e `cardChapter` dá 2 nos primeiros 1500 ms;
  `seek`/`chapter(1)` não dão cartão; `chapterPause` para na 1ª palavra do capítulo; `replaySlow` lê a frase a 75% e
  volta a 100% na próxima frase sem pausar; `"paragrafo"` para no fim do parágrafo; play depois de 120 s parado volta
  ao início da frase; `takeReadingStats` soma palavras avançadas.
- [ ] Rodar, ver falhar, implementar, ver passar, suíte inteira (paridade incluída).
- [ ] Commit `feat: sessão com início suave, cartão de capítulo, repetição lenta e pausa no parágrafo`.

### Tarefa 3: Marcas invisíveis no livro (itálico e notas)

**Files:** Create `app/lib/marks.lua`. Modify `app/lib/bookbuilder.lua`, `app/lib/book.lua`. Test `tests/test_marks.lua`.

**Interfaces — Produces:**
- `marks.EM_OPEN="\238\128\128"` (U+E000), `marks.EM_CLOSE="\238\128\129"`, `marks.note(k)` →
  `"\238\128\130" .. k .. "\238\128\131"`, `marks.strip(s)`, `marks.has(s)`.
- `Builder:text` tira as marcas; `Builder.italic[i]=true`; `Builder.noteRefs = { {at, id} }` (palavra com a marca
  grudada; marca sozinha → palavra anterior; antes da 1ª palavra → a próxima). `dropWords` remapeia os dois.
- `Builder:build()` produz `book.italic = { {first,last} }` e `book.noteRefs`.
- `Book:isItalic(i)`, `Book:notesIn(first, last)` (lista de `book.notes` com `first ≤ at ≤ last`); `book.notes`,
  `book.italic` padrão `{}`.

- [ ] Testes: `"uma \u{E000}palavra\u{E001} só"` → palavras `uma palavra só`, só a 2ª itálica; marca abrindo no meio
  (`"x\u{E000}y\u{E001}z"`) → palavra itálica; trecho de várias palavras vira uma faixa; nota grudada em
  `"humana”.\u{E002}1\u{E003}"` → palavra `humana”.` com nota 1 nela; nota sozinha → palavra anterior; nenhuma palavra
  contém byte `\238\128`; `dropWords` mantém itálico e notas nas palavras certas; `marks.strip` limpa tudo.
- [ ] Rodar, falhar, implementar, passar, suíte.
- [ ] Commit `feat: marcas invisíveis de itálico e nota no modelo do livro`.

### Tarefa 4: XHTML — itálico, chamadas com destino e células de tabela

**Files:** Modify `app/lib/formats/xhtml.lua`. Test `tests/test_epub.lua` (seção xhtml).

**Interfaces — Consumes:** `marks` (Tarefa 3). **Produces:**
- `em`, `i`, `cite`, `dfn`, `var` emitem `marks.EM_OPEN/CLOSE` (contagem de aninhamento; fora de `SKIP`).
- Chamada de nota (noteref ou link numérico) emite `marks.note(k)` e registra `blocks.calls[k] = { href, id, label }`
  (`id`: do `<a>` ou do `<sup>`/elemento que o contém, se houver). `role="doc-backlink"` ou `epub:type` com
  `backlink` somem sem marca.
- Blocos dentro de `<td>`/`<th>` ganham `cell = { table, row, col, head }`; `<caption>` vira bloco com
  `tableCaption = table`; `caption` entra em `BLOCK`. Tabela dentro de tabela conta como a de fora.
- `M.stripMarks = marks.strip` para quem usa texto fora do fluxo.

- [ ] Testes: `<p>Uma <em>bela <i>e</i> longa</em> frase</p>` → texto com um par de marcas; `<a id="r1"
  href="n.xhtml#n1"><sup>1</sup></a>` → marca de nota e `calls[1] = {href="n.xhtml#n1", id="r1", label="1"}`;
  backlink some sem marca; tabela 2×2 → 4 blocos com `cell` certo e a legenda com `tableCaption`.
- [ ] Rodar, falhar, implementar, passar, suíte (os EPUBs atuais ainda passam).
- [ ] Commit `feat: xhtml marca itálico, chamadas de nota e células de tabela`.

### Tarefa 5: EPUB — notas resolvidas, tabelas de dados e cache v3

**Files:** Modify `app/lib/formats/epub.lua`, `app/lib/store.lua`, `app/lib/bookbuilder.lua` (paradas com `kind`/
`rows`), `tools/build-fixtures.sh`. Create `tests/fixtures/notas-src/` (→ `notas.epub`). Test `tests/test_epub.lua`,
`tests/test_store.lua`.

**Interfaces — Produces:**
- `book.notes = { {at, label, text} }`: destino = bloco com a âncora (qualquer documento); bloco só com rótulo soma
  os seguintes (até outra âncora, título, 3 blocos ou 2000 caracteres); chamada cujo destino é o `id` de outra chamada
  não vira nota.
- Tabela de dados (≥ 2 linhas com ≥ 2 células) sai do fluxo e vira parada `{ at, kind="table", rows, caption,
  path="" }` em `book.images` (sempre mantida por `chooseImages`). Tabelas de layout ficam como hoje.
- Legendas, títulos de capítulo e textos de nota passam por `marks.strip`.
- `store.CACHE_VERSION = 3`: seções `notas` (`at\tlabel\ttext`), `itálico` (uma linha `first-last,...`), paradas com
  `kind` e `rows` (células com `\31`, linhas com `\30`, escapadas). `Store:loadOldWords(key)` aceita versões 2 e 1.
- `store.serialize`/`store.parse` exportados (usados por marcas e estatísticas).

- [ ] Fixture `notas-src`: capítulo com chamadas estilo calibre (`<a id="r1" href="notas.xhtml#n1"><sup>1</sup></a>`
  grudada em `humana”.`), EPUB 3 `noteref` para `<aside epub:type="footnote" id="f1">`, itálicos, uma tabela 3×3 com
  `<caption>` e uma tabela de layout 1×2; documento de notas com `<p id="n1"><a href="cap.xhtml#r1">1</a> Texto da
  nota.</p>`.
- [ ] Testes: notas com texto certo e na palavra certa; backlink não vira nota; `humana”.` sem dígito; itálico nas
  palavras certas; tabela 3×3 vira parada com 3 linhas e legenda, e as palavras dela não estão no fluxo; tabela de
  layout no fluxo; contagens de palavras de `mini`, `epub2`, `calibre`, `escaneado`, `paginas3` iguais às de antes
  (42, 11, 1220, 76, 15); cache v3 ida e volta com notas, itálico e tabela; `loadOldWords` lê um cache v2.
- [ ] Rodar, falhar, implementar, passar, suíte. Conferir os livros reais com `palavras.lua` (só a China muda: 2
  tabelas).
- [ ] Commit `feat: notas, itálico e tabelas no EPUB, cache v3`.

### Tarefa 6: Leitura — notas, itálico, palavras divididas e repetição lenta

**Files:** Create `app/ui/note_screen.lua`. Modify `app/ui/reader_screen.lua`, `app/ui/page_screen.lua`,
`app/ui/draw.lua` (`draw.toast`, `draw.wordPrint` com inclinação). Test `tests/test_ui.lua`.

**Interfaces — Produces:**
- `Reader.splitWord(font, word, maxW)` → lista de pedaços (cada um cabe; hífen no fim de todos menos o último; corte
  preferido logo depois de um `-`).
- `Reader.notesNear(book, i)` → notas da frase anterior até a palavra `i` (ordem do texto).
- `NoteScreen.new(notes, start)`; ↑/↓ rolam, ←/→ trocam, A/B fecham.
- `draw.toast(text, theme)` (pílula no alto, centro); `draw.wordPrint(font, colored, x, y, italic)` (`kx=-0.2` em
  torno do meio da linha).
- Leitura: ponto de nota, R3 abre notas (ou aviso "Nenhuma nota nesta frase"), L3 `replaySlow`, rodapé "devagar".

- [ ] Testes (fonte falsa de 10 px por byte): `splitWord(font, string.rep("a", 80), 600)` → 2 pedaços, o 1º termina
  em `-`, cada um ≤ 600 px; palavra com hífen corta no hífen; `notesNear` pega nota da frase anterior e ignora a de
  duas frases antes; `NoteScreen` com 3 notas: → vai para a 2ª, B fecha.
- [ ] Rodar, falhar, implementar, passar, suíte. Captura `tools/screenshot.sh nota "..."` com `notas.epub`.
- [ ] Commit `feat: notas na leitura, itálico, palavras longas divididas e repetição lenta`.

### Tarefa 7: Leitura — cartão de capítulo, espiar, contexto, segurar A

**Files:** Modify `app/ui/reader_screen.lua`. Test `tests/test_ui.lua`.

**Interfaces — Consumes:** Tarefas 1 e 2. **Produces:** `Reader:release(name, now)`; `Reader.contextText(book, i)` →
texto da frase anterior a `i` (ou ""); `Reader.PEEK_MS = 350`.

- [ ] Testes: toque em X (solta antes de 350 ms) empurra a visão de página; segurar X 400 ms pausa e liga `peeking`,
  soltar desliga e volta a ler se lia; `aButton="segurar"`: A apertado lê, soltar pausa na hora; `contextText` dá a
  frase anterior; ao abrir com `resumeContext` o índice vai ao início da frase.
- [ ] Rodar, falhar, implementar, passar, suíte. Capturas do cartão e do espiar.
- [ ] Commit `feat: cartão de capítulo, espiar com X, contexto ao retomar e segurar A`.

### Tarefa 8: Navegar (Y) — capítulos, marcas, imagens, ir para; marcadores

**Files:** Create `app/lib/jump.lua`, `app/lib/bookmarks.lua`, `app/ui/navigate_screen.lua`. Delete
`app/ui/chapters_screen.lua`. Modify `app/ui/reader_screen.lua` (Y, Select, fita), `app/ui/image_screen.lua` (modo
galeria: ←/→, X "ir para o texto"). Test `tests/test_navigate.lua`, `tests/test_bookmarks.lua`.

**Interfaces — Produces:**
- `jump.page(book, n)` → índice ou nil; `jump.percent(book, p)` → índice no início da frase.
- `bookmarks.load(dataDir, key)` → lista `{ {index, created, text} }`; `bookmarks.toggle(list, book, i, now)` →
  `added`; `bookmarks.save(dataDir, key, list, info)` (`info = {title, author, label = function(index)}`) grava a
  lista e o texto legível `dados/marcas/<título>.txt`.
- `Navigate.new(reader, tab)`; `Navigate.TABS = {"capitulos","marcas","imagens","ir"}`.
- `ImageScreen.new({ images, total, start, gallery = true, onJump = fn(at), ... })`.

- [ ] Testes: `jump.page` acha rótulo exato e o seguinte numérico; sem páginas → nil; `jump.percent(book, 50)` no
  início de frase; toggle marca e desmarca a mesma frase; arquivo legível tem título, rótulo e frase; Navegar num livro
  sem capítulos, marcas nem imagens abre e troca de aba sem erro; "ir" sem páginas começa em Porcentagem.
- [ ] Rodar, falhar, implementar, passar, suíte. Capturas das quatro abas.
- [ ] Commit `feat: menu Navegar com marcas, galeria e ir para`.

### Tarefa 9: Tela de tabela

**Files:** Create `app/ui/table_view.lua`. Modify `app/ui/image_screen.lua` (parada `kind="table"`). Test
`tests/test_ui.lua`.

**Interfaces — Produces:** `table_view.layout(rows, font, maxColW)` → `{ colW = {...}, rowH = {...}, width, height,
lines = {[r][c] = {linhas}} }`; `table_view.draw(layout, x, y, theme, font)`.

- [ ] Testes: 2 colunas com textos de 5 e 40 caracteres → larguras pelo conteúdo, a 2ª limitada a 280 e quebrada em
  mais linhas; linha com menos células não quebra.
- [ ] Rodar, falhar, implementar, passar, suíte. Captura da tabela do `notas.epub`.
- [ ] Commit `feat: tela de tabela`.

### Tarefa 10: Biblioteca — seções, autor e tempo, capas, detalhes

**Files:** Create `app/lib/covers.lua`, `app/ui/details_screen.lua`. Modify `app/ui/library_screen.lua`,
`app/lib/library.lua`, `app/ui/reader_screen.lua` (`save` grava `author`, `remainingMs`, `finished`, `chapters`,
`pagesLabel`, `images`). Test `tests/test_library.lua`.

**Interfaces — Produces:**
- `library.sections(items, lastRel)` → linhas `{header="Lendo"}` / `{item, continue}`; `item.author`,
  `item.remainingMs`, `item.finished`.
- `covers.coverHref(archive)` → caminho da capa no zip ou nil; `covers.file(dataDir, key)` → `.png`;
  `covers.make(item, dataDir)` → true/false (LÖVE); `covers.missing(item, dataDir)` → bool.
- `Details.new(item)`: A lê, ações "Recomeçar do início", "Marcar como lido/não lido".

- [ ] Testes: seções na ordem Lendo/Novos/Terminados, vazias somem, "Continuar" no topo; progresso antigo sem campos
  novos não quebra; `coverHref` acha `meta cover`, `cover-image` e a 1ª imagem (fixtures `calibre`, `mini`).
- [ ] Rodar, falhar, implementar, passar, suíte. Capturas da biblioteca com capas e dos detalhes.
- [ ] Commit `feat: biblioteca com seções, capas e detalhes do livro`.

### Tarefa 11: Ajustes em abas, prévia ao vivo, mapa dos botões, tema noturno, brilho e bateria

**Files:** Create `app/ui/controls_screen.lua`, `app/lib/brightness.lua`. Modify `app/ui/settings_screen.lua`,
`app/ui/theme.lua` (`M.active(cfg, hour)`), `app/main.lua` (`ctx.theme` com tema noturno), `app/ui/reader_screen.lua`
(Select segurado, Select+↑/↓, bateria). Test `tests/test_ui.lua`, `tests/test_theme.lua`, `tests/test_brightness.lua`.

**Interfaces — Produces:**
- `Settings.TABS = { {name, rows} }`; cada linha tem `key` (ou `action`).
- `theme.active(cfg, hour)` → nome do tema.
- `brightness.new({ dir, run })` → `:get()` → % ou nil; `:step(dir)` → % ou nil.
- `Controls.new()` (tela) e `Controls.draw(theme)` (desenho, usado também por cima da leitura).

- [ ] Testes: todas as chaves de `DEFAULT_CONFIG` usadas em alguma aba; L1/R1 trocam aba; `theme.active` com noite
  21–7 às 22h e às 6h dá o noturno e às 12h o normal; `brightness` com pasta falsa: 100 de 255 + passo → 126, nunca
  abaixo de 5%; sem pasta → nil.
- [ ] Rodar, falhar, implementar, passar, suíte. Capturas das abas e do mapa.
- [ ] Commit `feat: ajustes em abas, prévia do ritmo, mapa dos botões, tema noturno e brilho`.

### Tarefa 12: Estatísticas, resumo da sessão, timer e livro terminado

**Files:** Create `app/lib/stats.lua`, `app/ui/stats_screen.lua`. Modify `app/ui/reader_screen.lua`,
`app/ui/library_screen.lua` (Y, cartão de resumo). Test `tests/test_stats.lua`.

**Interfaces — Produces:** `stats.load(dataDir)` → objeto com `:add(day, ms, words)`, `:finish(key, title, time)`,
`:save()`, `:summary(today)` → `{ todayMs, todayWords, week = {7 × ms}, weekMs, streak, avgWpm, finished,
recent = { {title, time} } }`; `stats.day(time)` → `"AAAA-MM-DD"`.

- [ ] Testes: somas por dia; sequência conta dias seguidos até hoje (ou até ontem, se hoje ainda é 0); ppm médio de
  30 dias; terminados recentes em ordem; timer de 5 min pede pausa no parágrafo e mostra a mensagem.
- [ ] Rodar, falhar, implementar, passar, suíte. Captura da tela de estatísticas.
- [ ] Commit `feat: estatísticas, resumo da sessão e timer de leitura`.

### Tarefa 13: Capas e dados no EmulationStation

**Files:** Create `app/lib/gamelist.lua`. Modify `app/ui/library_screen.lua` / `app/main.lua` (escrever ao sair).
Test `tests/test_gamelist.lua`.

**Interfaces — Produces:** `gamelist.merge(xml, entries)` → xml; `gamelist.entry(item, coverFile)` →
`{ path, name, desc, developer, image }`; `gamelist.write(booksDir, entries)` → ok.

- [ ] Testes: arquivo inexistente → lista nova; jogo existente mantém `favorite`, `playcount`, `lastplayed` e ganha
  `desc`/`image`; jogo que não é livro fica intacto; caracteres `&<>"` escapados; ida e volta estável (mesclar duas
  vezes dá o mesmo texto); cópia de segurança só na primeira escrita.
- [ ] Rodar, falhar, implementar, passar, suíte.
- [ ] Commit `feat: capas e dados dos livros no EmulationStation`.

### Tarefa 14: Conversão de formatos na instalação

**Files:** Modify `instalar-no-cartao.sh`. Test `tests/test_launch.sh` (ou novo `tests/test_instalar.sh`).

- [ ] Teste: `--destino` temporário com `ebook-convert` falso no `PATH` (cria um EPUB vazio) e um `.mobi` → o EPUB
  aparece em `books/`; sem `ebook-convert` → aviso e o `.mobi` não é copiado.
- [ ] Implementar, rodar o teste, commit `feat: instalador converte MOBI, AZW3, FB2 e DOCX com o Calibre`.

### Tarefa 15: Livro de exemplo, README e verificação final

**Files:** Modify `app/exemplo/Bem-vindo ao Leitor RSVP.txt`, `README.md`, `docs/img/*.png`.

- [ ] Livro de exemplo e README com os botões e recursos novos.
- [ ] Suíte inteira; `palavras.lua` nos livros reais (só a China muda); capturas novas no README.
- [ ] Commit `docs: README e livro de exemplo da rodada 2`.
