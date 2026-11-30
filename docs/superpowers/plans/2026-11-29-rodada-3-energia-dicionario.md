# Rodada 3 (energia, relógio, bateria e dicionário) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** o console se comporta como um leitor de livros: liga no livro, dorme quando largado, mostra bateria e hora
confiáveis, cursor na página e dicionário pt/en no R3.

**Architecture:** módulos puros em `app/lib/` (bateria, energia, gancho de boot, relógio, dicionário, palavras
consultadas), cada um com testes no PC e comandos de sistema passados por `ctx.run` (falso nos testes). As telas em
`app/ui/` só desenham e chamam os módulos. A conversão do dicionário roda no PC (`tools/dicionario.py`); o console
faz busca binária direto nos arquivos.

**Tech Stack:** LÖVE 11.4 / LuaJIT (app), Python 3 sem dependências (conversão), bash (lançador, instalador, testes).

**Spec:** `docs/superpowers/specs/2026-11-29-rodada-3-energia-dicionario-design.md`

## Global Constraints

- `pacing.wordDurationMs` não muda; `luajit tests/run.lua` inclui o teste de paridade e ele passa sem alteração.
- Nenhum botão muda de função, exceto R3 (Consultar) e o A da visão de página (lê do cursor).
- Comandos de sistema sempre com `sudo -n` e por `ctx.run(cmd) → boolean`; sem `sudo`, a função degrada (escurece só,
  avisa "não foi possível") e nunca trava.
- Tudo o que o app grava fica em `dados/` (o instalador faz `rsync --delete --exclude dados/`), exceto o gancho de boot,
  `~/.config/leitor-rsvp-boot` e o despertador do RTC.
- Dicionários nunca no git: `.dicionarios/` e `dicionarios-fonte/` ficam fora (`.gitignore`).
- Textos da interface em português do Brasil, no tom das telas atuais.
- Rodar a suíte: `source tools/env.sh && luajit tests/run.lua` (base: 265 ok), mais `bash tests/test_launch.sh` e
  `bash tests/test_instalar.sh`.
- Commits na branch `feat/rodada-3`, com `user.email` noreply já configurado; mensagem sem linha de atribuição
  (regra do CLAUDE.md do Arthur).

## Review Focus

1. Palavra do livro com pontuação, aspas, maiúscula, marca invisível de itálico/nota, hífen ou "'s" ("«Casa»,",
   "Disse-lhe", "WORLD's") → acha o verbete. Teste na Task 7.
2. Dicionário ausente, truncado ou com índice corrompido no cartão → o painel diz "não instalado" ou "nenhuma
   definição", nunca erro de Lua. Teste na Task 7.
3. `systemctl suspend` falha ou volta na hora → o app não entra num laço de suspensões; espera o tempo inteiro de novo.
   Teste na Task 11.
4. Script do ES mudado por uma atualização do ArkOS (sem o ponto de inserção) ou leitor apagado do cartão → o gancho não
   mexe no arquivo, ou o boot segue para o ES. Teste na Task 13.
5. Fuso que não existe em `/usr/share/zoneinfo` ou `date -s` falhando → nada muda e aparece o aviso. Teste na Task 14.

---

### Task 1: Analógico direito na entrada

**Files:**
- Modify: `app/lib/input.lua`
- Test: `tests/test_input.lua`

**Interfaces:**
- Produces: eventos `rleft`, `rright`, `rup`, `rdown` (apertar, repetir com `rep = true`, soltar) a partir de
  `gamepadAxis("rightx"|"righty", v, now)`; `inp:isHeld("rleft")` etc.; `M.R3_GUARD_MS = 250`.

- [ ] **Step 1: Write the failing tests** em `tests/test_input.lua`:
  - `"analógico direito vira rleft/rright/rup/rdown com repetição"`: `gamepadAxis("rightx", 0.7, 0)` → `poll(0)` =
    `"rright"`; `poll(529)` = `"rright*,rright*"`; `gamepadAxis("rightx", 0.2, 540)` → evento `rright^`;
    `gamepadAxis("righty", -0.8, 600)` → `"rup"`.
  - `"analógico direito não mexe no direcional"`: `gamepadAxis("rightx", -1, 0)` → `isHeld("left") == false`.
  - `"R3 logo depois de mexer o analógico direito é ignorado"`: `gamepadAxis("rightx", 1, 0)`,
    `gamepadAxis("rightx", 0, 50)`, `gamepadPressed("rightstick", 200)` → `poll(200)` não tem `"r3"`;
    `gamepadPressed("rightstick", 400)` (depois de soltar) → tem `"r3"`.
- [ ] **Step 2:** `luajit tests/run.lua tests/test_input.lua` → as três falham.
- [ ] **Step 3:** em `I:gamepadAxis`, `rightx`/`righty` chamam `axisDirection` com ids `"rx-"`, `"rx+"`, `"ry-"`,
  `"ry+"`; `REPEATS` ganha os quatro nomes; guardar `self.rightMovedAt = now` sempre que o eixo direito passar de
  `RELEASE` em módulo; `gamepadPressed("rightstick")` descarta o aperto se `now - rightMovedAt < M.R3_GUARD_MS`.
- [ ] **Step 4:** a suíte inteira passa.
- [ ] **Step 5: Commit** `feat: analógico direito na entrada e trava do R3`

### Task 2: Módulo de bateria, porcentagem na pausa e ícone carregando

**Files:**
- Create: `app/lib/battery.lua`
- Modify: `app/ui/reader_screen.lua` (tirar `BATTERY_*`, `batteryWarning`, `readLine`, `M:battery`; usar
  `ctx.battery`), `app/ui/draw.lua:94-102` (`M.battery`), `app/main.lua` (criar `ctx.battery`, chamar `update`)
- Test: `tests/test_battery.lua` (novo), `tests/test_ui.lua` (o teste "avisos de bateria fraca uma vez cada" passa a
  usar o módulo)

**Interfaces:**
- Produces:
  - `battery.new({ root = "/sys/class/power_supply", file = dados .. "/bateria.txt" }) → B`
  - `B:update(nowMs, wallS) → warningText|nil`: relê a cada `battery.EVERY_MS = 10000` (ou na hora depois de
    `B:refresh()`); devolve o aviso de 10%/5% uma vez (regras atuais de `batteryWarning`, texto do 10% ganha
    `" · " .. estimativa .. " de leitura"` quando houver estimativa).
  - `B:pct() → number|nil`, `B:status() → string|nil`, `B:charging() → boolean` (status `"Charging"`),
    `B:full() → boolean` (`"Full"`), `B:voltage() → volts|nil`, `B:estimate() → horas|nil`, `B:estimateText() →
    "~5 h"|nil`, `B:refresh()`, `B:sleptFor(seconds)` (descarta as amostras abertas), `B:save()`.
  - `battery.formatHours(h)`: `h >= 2` → `"~" .. math.floor(h + 0.5) .. " h"`; `1 <= h < 2` →
    `"~1h" .. string.format("%02d", minutos)` arredondando os minutos para múltiplo de 10; `h < 1` →
    `"~" .. minutos .. " min"` (múltiplo de 10, mínimo 10).
  - `battery.findRoot(root) → dir|nil`: primeiro nome em ordem alfabética que contém `"bat"` (minúsculas), senão
    `root .. "/battery"` se existir.
  - `draw.battery(x, y, pct, theme, state)` com `state` `nil | "charging" | "full"`: raio em polígono dentro do
    contorno quando `"charging"`; `"full"` desenha cheio.

- [ ] **Step 1: Write the failing tests** (`tests/test_battery.lua`, pasta sysfs falsa num `os.tmpname()` com
  `battery/capacity`, `status`, `voltage_now`):
  - `"lê porcentagem, status e tensão; relê só depois de 10 s"`: capacity 62, status Discharging, voltage 3780000 →
    `pct() == 62`, `voltage() == 3.78`; muda o arquivo para 61, `update(5000)` → ainda 62; `update(10000)` → 61.
  - `"acha a pasta da bateria como o ES"`: pastas `ac`, `rk817-battery` → `findRoot` termina em `/rk817-battery`.
  - `"carregando e cheio"`: status Charging → `charging() == true`; Full → `full() == true`.
  - `"estimativa só depois de 3 pontos de queda e ignora suspensão"`: amostras 80→77 em 36 min de app acordado →
    `estimate()` ≈ 77 / 5 por hora = 15,4 h; com `sleptFor(3600)` entre 79 e 78, esse trecho não entra na taxa.
  - `"formato das horas"`: `formatHours(5.2) == "~5 h"`, `formatHours(1.5) == "~1h30"`, `formatHours(0.66) ==
    "~40 min"`, `formatHours(0.05) == "~10 min"`.
  - `"taxa gravada vale na próxima sessão"`: `save()`, novo `battery.new` com o mesmo `file` → `estimate()` não nil.
  - `"avisos de 10% e 5% uma vez cada, de novo depois de carregar"` (move o teste atual de `test_ui.lua`).
- [ ] **Step 2:** rodar `tests/test_battery.lua` → falha (módulo não existe).
- [ ] **Step 3:** implementar `battery.lua`. Taxa: média móvel exponencial (peso 0,3 por medida nova) de
  `quedaPct / horasAcordado`, medida a cada ponto que cai; `estimate = pct / taxa`. Arquivo `bateria.txt` com
  `rate=<n>` no formato do `store` (pode reusar o `serialize`/`parse` expondo-os em `store.lua`).
- [ ] **Step 4:** no `reader_screen`, `drawTop` desenha, com a leitura pausada, `"62%"` (ou `"62% · ~5 h"`) à esquerda
  do ícone, na mesma fonte (16) e cor `t.subtle`; o ícone recebe o estado de carga. `M:update` passa a ler o aviso de
  `ctx.battery:update(now, os.time())` e, com aviso, grava o progresso e mostra o toast por `BATTERY_WARNING_MS`
  (mantido em 4000). No `main.lua`, `ctx.battery = require("battery").new({ file = p.data .. "/bateria.txt" })` e
  `love.quit` chama `ctx.battery:save()`.
- [ ] **Step 5:** adicionar em `test_ui.lua` `"leitura: pausado mostra a porcentagem; lendo, só o ícone"` usando uma
  bateria falsa (`{ pct = 62, ... }`) e um `draw.print` interceptado que anota os textos.
- [ ] **Step 6:** suíte passa; `tools/screenshot.sh bateria-pausa "a,wait:500,a"` mostra o número (conferir a captura).
- [ ] **Step 7: Commit** `feat: bateria em módulo, porcentagem na pausa, ícone carregando e estimativa`

### Task 3: Barra de progresso por capítulo

**Files:**
- Modify: `app/lib/session.lua`, `app/lib/store.lua` (`DEFAULT_CONFIG.progressBar = "livro"`),
  `app/ui/reader_screen.lua` (`footerText`, `drawBottom`), `app/ui/settings_screen.lua` (aba Tela, depois de
  "Rodapé")
- Test: `tests/test_session.lua`, `tests/test_ui.lua`

**Interfaces:**
- Produces: `S:chapterProgress() → 0..1` (posição dentro do capítulo da palavra atual; sem capítulos = `progress()`);
  `reader_screen.barFraction(cfg, s)`; linha de ajuste `"Barra de progresso"` com `{ "livro", "Livro inteiro" },
  { "capitulo", "Capítulo atual" }`.

- [ ] **Step 1: Write the failing tests:**
  - `"sessão: progresso dentro do capítulo"`: livro com capítulos começando em 1 e 11, 20 palavras; `seek(16)` →
    `chapterProgress() == (16 - 11 + 1) / 10`; livro sem capítulos → igual a `progress()`.
  - `"leitura: barra e porcentagem por capítulo"`: `cfg.progressBar = "capitulo"`, `footer = "porcentagem"` →
    `footerText` == `"60% do capítulo"`; `progressBar = "livro"` → `"80%"` (como hoje).
- [ ] **Step 2:** falham.
- [ ] **Step 3:** implementar; `drawBottom` usa `M.barFraction(cfg, s)` na barra.
- [ ] **Step 4:** suíte passa (inclui "toda chave da configuração está em alguma aba").
- [ ] **Step 5: Commit** `feat: barra de progresso do livro ou do capítulo`

### Task 4: Página atual e total na biblioteca

**Files:**
- Modify: `app/ui/reader_screen.lua` (`M:save` grava `pageLabel`), `app/lib/library.lua` (lê `pageLabel`),
  `app/ui/library_screen.lua` (`drawItem`)
- Test: `tests/test_library.lua`, `tests/test_ui.lua`

**Interfaces:**
- Consumes: `Book:pageOf(i)`, `book.pages[k].label/kind`, `reader_screen.pagesLabel(book)` (já existe: total).
- Produces: `reader_screen.currentPageLabel(book, i) → "89"|"~12"|nil`;
  `library_screen.progressText(it) → "42% · p. 89/624"|"42% · ~p. 12/412"|"42%"|""`.

- [ ] **Step 1: Write the failing tests:**
  - `"biblioteca: porcentagem, página atual e total"`: `{ progress = 0.42, pageLabel = "89", pagesLabel = "624" }` →
    `"42% · p. 89/624"`; `{ progress = 0.42, pageLabel = "~12", pagesLabel = "~412" }` → `"42% · ~p. 12/412"`;
    sem `pageLabel` → `"42%"`; `finished = true` → `""`.
  - `"leitura: progresso grava a página atual"` (no teste existente de progresso): livro com páginas virtuais →
    `saved[#saved].pageLabel == "~1"`.
  - `"biblioteca: lê pageLabel do progresso"` em `test_library.lua`.
- [ ] **Step 2:** falham.
- [ ] **Step 3:** implementar; `drawItem` troca o texto do canto direito por `M.progressText(it)`.
- [ ] **Step 4:** suíte passa.
- [ ] **Step 5: Commit** `feat: página atual e total na biblioteca`

### Task 5: Cursor na visão de página, palavra a palavra na pausa e analógico direito na imagem

**Files:**
- Modify: `app/ui/page_screen.lua`, `app/ui/reader_screen.lua` (`button`: `rleft`/`rright` com a leitura pausada),
  `app/ui/image_screen.lua:195-215` (pan também com `rleft/rright/rup/rdown`)
- Test: `tests/test_ui.lua`

**Interfaces:**
- Consumes: eventos da Task 1.
- Produces: `page_screen` com campos `cursor` (índice da palavra) e `reading` (índice da sessão ao abrir);
  `P:moveWord(dir)`, `P:moveLine(dir)`; `A` lê de `cursor`; `P:cursorWord() → string` (usado pela Task 8).

- [ ] **Step 1: Write the failing tests** (com o livro de `reader()`; fonte falsa 10 px/byte, então as linhas são
  previsíveis):
  - `"página: analógico direito anda palavra a palavra e passa de parágrafo"`: abre na palavra 4; `rright` → cursor 5;
    `rright` até o fim do parágrafo 1 → próximo `rright` abre o parágrafo 2 com cursor = `paraStarts[2]`; `rleft` volta
    à última palavra do parágrafo 1.
  - `"página: ↑/↓ do analógico vão para a palavra mais perto na linha vizinha"`: parágrafo longo (fixture com 40
    palavras de 4 letras) → `rdown` de uma palavra na coluna x≈100 vai para a da linha de baixo com centro mais perto.
  - `"página: A lê a partir do cursor"`: `rright`, `rright`, `a` → `session:index() == 6` e lendo.
  - `"página: rolar puxa o cursor para a tela"`: parágrafo com 60 linhas; `r1` (rola uma tela) → cursor na primeira
    linha visível.
  - `"página: parágrafo maior que WINDOW move a janela com o cursor"`: `WINDOW = 50` temporário no teste, 120 palavras,
    `rright` 60 vezes → `cursor == 64` e `first <= 64 <= last`.
  - `"leitura: analógico direito anda uma palavra só pausado"`: pausado em 4, `rright` → 5, `rleft` → 4; lendo,
    `rright` não muda o índice.
  - `"imagem: analógico direito move a imagem com zoom"`: com zoom > 1 e `ctx.held = function(n) return n ==
    "rright" end`, `update` desloca o centro como `"right"`.
- [ ] **Step 2:** falham.
- [ ] **Step 3:** implementar. Desenho: cursor com a caixa de destaque atual; `reading`, quando diferente do cursor e
  visível, sublinhado de 2 px em `t.accent`. Dicas: `{ "A", "ler daqui" }, { "R3", "consultar" }, { "lr",
  "parágrafo" }, { "ud", "rolar" }`, imagem e B como hoje (cabe? se não couber, tirar "rolar"). Na espiada, sem cursor.
- [ ] **Step 4:** suíte passa (os testes atuais de página continuam: A sem mexer lê da palavra marcada; A em outro
  parágrafo lê do início dele).
- [ ] **Step 5: Commit** `feat: cursor na página pelo analógico direito`

### Task 6: Conversão do dicionário no PC

**Files:**
- Create: `tools/dicionario.py`, `tests/fixtures/dict/mini-pt.df`, `tests/fixtures/dict/mini-en.df`,
  `tests/test_dicionario.sh`
- Modify: `.gitignore` (`.dicionarios/`)

**Interfaces:**
- Produces: `python3 tools/dicionario.py ENTRADA(.df|.df.bz2) LANG SAIDA_DIR` → `SAIDA_DIR/LANG.dat`, `LANG.idx`,
  `LANG.fold`; imprime `LANG: N verbetes, M chaves`. Formatos (lidos pela Task 7):
  - `.dat`: verbetes concatenados em UTF-8; cada um: linha 1 = verbete; linha opcional `~ <pronúncia>`; blocos com
    linha `# <classe>` seguida de acepções `1. texto`, subacepções `   a. texto`, sub-sub `      i. texto`; uma linha
    em branco entre blocos; termina com `\n`.
  - `.idx` e `.fold`: linhas `chave\tdesloc,tam[;desloc,tam...]\n`, ordenadas por bytes da chave, sem chaves
    repetidas (verbetes da mesma chave juntados na ordem: verbete exato primeiro, depois os que a têm como forma, na
    ordem do arquivo). Chave do `.fold` = chave sem acento (NFD, sem combinantes), mesma junção.
  - Chave = `str.lower()` do verbete ou forma, sem pontuação nas pontas; entradas cujo verbete tem espaço ficam fora
    do índice e do `.dat`.

- [ ] **Step 1: Write the fixtures and the failing test.** `mini-pt.df` (escrito à mão no formato reader.dict) com:
  `correr` (& correram, & corria), `ir` (& foi), `ser` (& foi), `adjectivação` (definição `vide adjetivação`),
  `adjetivação`, `pé-de-moleque`, `voltar a si` (expressão), `água`, um `<svg>` numa definição e `&#32;`.
  `mini-en.df`: `run` (& ran, & running), `mouse` (& mice), `world`. `tests/test_dicionario.sh` roda a conversão num
  `mktemp -d` e confere: `grep -c` de linhas no `.idx`; `grep "^foi	"` tem dois pares; `grep "^voltar a si"` não
  existe; `.fold` tem `agua	`; o texto de `água` no `.dat` não tem `<` nem `&#`; a ordem do `.idx` é a de
  `LC_ALL=C sort`.
- [ ] **Step 2:** `bash tests/test_dicionario.sh` → falha (script não existe).
- [ ] **Step 3:** implementar com `bz2`, `html.parser`, `unicodedata`. Na pronúncia do português, se houver `BR:`,
  manter só a parte BR. Remover `<svg>…</svg>`, `<table>…</table>`, `<sub>`/`<sup>` viram texto simples.
- [ ] **Step 4:** teste passa. Converter os dois arquivos reais:
  `python3 tools/dicionario.py "../dicionarios-fonte/pt/dict-pt-pt-noetym.df.bz2" pt .dicionarios` e o mesmo com `en`;
  anotar tamanhos (`du -sh .dicionarios/*`). Se passar de 150 MB somados, aplicar o corte de acepções além da 12ª por
  classe no inglês (documentar no `--help`) e reconverter.
- [ ] **Step 5: Commit** `feat: conversão dos dicionários reader.dict para o formato do leitor`

### Task 7: Busca no dicionário e idioma do livro

**Files:**
- Create: `app/lib/dictionary.lua`
- Test: `tests/test_dictionary.lua` (gera os arquivos com `os.execute("python3 tools/dicionario.py tests/fixtures/dict/mini-pt.df pt " .. tmp)` no começo)

**Interfaces:**
- Consumes: formatos da Task 6.
- Produces:
  - `dictionary.normalize(word) → key|nil`: tira os marcadores invisíveis do modelo do livro (os mesmos que
    `Book:isItalic`/notas usam — conferir em `bookbuilder.lua`), aspas e pontuação das pontas, minúsculas (UTF-8 via
    `unicode.lua`/`normalize.lua` existentes).
  - `dictionary.fold(key) → key sem acento`.
  - `dictionary.open(dir, lang) → D|nil, erro` (nil se faltar qualquer um dos três arquivos).
  - `D:lookup(word) → { key = string, entries = { { head = string, text = string }, ... }, tried = {...} }`; ordem
    de tentativa: chave → `.fold` → parte antes do primeiro hífen → (en) sem `'s`/`’s` final. Entrada cujo texto é só
    remissão (`^vide (%S+)`, `^o mesmo que (%S+)`, `^see (%S+)`, sem mais acepções) ganha o verbete alvo em seguida
    (um nível, sem repetir).
  - `D:neighbors(word, n) → { key, ... }` (as `n` chaves vizinhas no `.idx` em volta da posição onde a palavra
    entraria).
  - `D:close()`.
  - `dictionary.detect(words, maxN) → "pt"|"en"` (conta, nas primeiras `maxN = 3000` palavras normalizadas, as listas
    `PT = { de, que, não, uma, para, com, os, as, é, da, do, em, no, na, se, por }` e
    `EN = { the, and, of, to, is, that, it, with, was, for, in, he, she, you, on, as }`; empate = "pt").
  - `dictionary.LANGS = { "pt", "en" }`, `dictionary.LABELS = { pt = "Português", en = "English" }`.
  - Busca binária com `f:seek("set", pos)` e leitura até `\n`; índice esparso opcional; arquivo aberto uma vez por
    `D`.

- [ ] **Step 1: Write the failing tests:**
  - `"normaliza palavra do livro"`: `normalize("«Casa»,") == "casa"`, `normalize("Disse-lhe") == "disse-lhe"`,
    `normalize("...") == nil`.
  - `"acha por verbete e por forma"`: `lookup("correram").entries[1].head == "correr"`; `lookup("foi")` tem 2
    entradas, `ir` e `ser` na ordem do arquivo.
  - `"sem acento na segunda tentativa"`: `lookup("agua").entries[1].head == "água"`.
  - `"hífen e 's"`: `lookup("correr-lhe").entries[1].head == "correr"`; no inglês, `lookup("World's")` acha `world`.
  - `"remissão mostra o verbete alvo"`: `lookup("adjectivação")` tem `adjectivação` e depois `adjetivação`.
  - `"sem resultado, vizinhas"`: `#lookup("zzz").entries == 0`; `neighbors("corre", 3)` contém `"correr"`.
  - `"dicionário ausente ou quebrado"` (Review Focus 2): `open(tmpVazio, "pt") == nil`; `.idx` truncado no meio de uma
    linha → `lookup` devolve `entries` vazio sem erro.
  - `"idioma pelo texto"`: palavras de uma frase em inglês → `"en"`; em português → `"pt"`.
  - `"busca rápida"`: 1 000 buscas no fixture em < 0,5 s no PC (medida com `os.clock`).
- [ ] **Step 2:** falham.
- [ ] **Step 3:** implementar.
- [ ] **Step 4:** suíte passa. Medir no PC com o `.dicionarios/en.*` real: 200 buscas aleatórias, média < 10 ms
  (anotar no commit).
- [ ] **Step 5: Commit** `feat: busca no dicionário e idioma do livro`

### Task 8: Painel Consultar no R3

**Files:**
- Create: `app/ui/lookup_screen.lua`
- Modify: `app/ui/reader_screen.lua` (R3, `dictLang` no progresso, dica "R3 consultar"), `app/ui/page_screen.lua`
  (R3 = consultar o cursor), `app/main.lua` (`ctx.dictionaries`), `app/lib/paths.lua` (`p.dicts = appDir ..
  "/dicionarios"`, sobrescrito por `LEITOR_DICIONARIOS` nos testes e capturas), `app/ui/controls_screen.lua`
  (`"R3", "consultar"` e `"analógico direito: palavra"` no rodapé)
- Test: `tests/test_ui.lua`

**Interfaces:**
- Consumes: `dictionary.open/lookup/neighbors/detect` (Task 7), `reader_screen.notesNear(book, i)`,
  `page_screen:cursorWord()` (Task 5), `note_screen` (conteúdo da nota).
- Produces:
  - `ctx.dictionaries`: `{ get = function(lang) → D|nil }` com abertura preguiçosa e cache.
  - `lookup_screen.new({ word = string, notes = list|nil, noteStart = k|nil, lang = "pt"|"en", onLang =
    function(lang), onFound = function(result, lang) })`; `S.tabs` = `{ "pt", "en" }` mais `"nota"` se `notes`
    não vazio; aba inicial `"nota"` se houver notas, senão `lang`.
  - Progresso do livro ganha `dictLang`; na primeira abertura sem `dictLang`, `dictionary.detect(book.words, 3000)`.

- [ ] **Step 1: Write the failing tests:**
  - `"leitura: R3 abre o dicionário da palavra atual"`: sem notas, `seek(3)`, `r3` → `pushed[1]` é lookup com
    `word == book.words[3]` e aba inicial `"pt"`; a leitura está pausada.
  - `"leitura: R3 com nota na frase abre na aba Nota"`: notas como no teste atual do R3 → aba `"nota"`, `noteStart == 2`.
  - `"consulta: L1/R1 trocam de aba e gravam o idioma"`: `r1` de `"pt"` → `"en"`, `onLang` recebe `"en"`; `l1` volta.
  - `"consulta: ←/→ trocam de verbete e B fecha"`: com o dicionário de fixture, `"foi"` → `k = 1`, `right` → `2`.
  - `"consulta: sem dicionário, aviso"`: `ctx.dictionaries.get = function() return nil end` → `S.message ==
    "Dicionário não instalado. No PC, rode o instalador com os dicionários (veja o README)."`
  - `"consulta: sem definição, parecidas"`: palavra inexistente → `S.message` começa com `"Nenhuma definição para "` e
    `S.similar` tem até 3 chaves.
  - `"página: R3 consulta a palavra do cursor"`: `rright`, `r3` → lookup com `word == book.words[5]`.
  - Atualizar `"leitura: R3 abre a nota mais recente; sem nota, aviso"` para o novo comportamento (sem nota → lookup).
- [ ] **Step 2:** falham.
- [ ] **Step 3:** implementar. Desenho: `draw.tabs(labels, ativa, t, word)` no topo; corpo com a fonte de leitura em 24
  px, `draw.wrap` por linha do `.dat`; `# classe` em `t.accent`, `~ pronúncia` em `t.subtle` alinhada à direita da
  linha do verbete, acepções com recuo de 24 px por nível (contar espaços iniciais), linha do verbete em
  `t.foreground` 26 px; rolagem e barra como em `note_screen`; dicas `{ "L1/R1", "aba" }, { "ud", "rolar" }`, mais
  `{ "lr", "verbete k/n" }` quando `n > 1`, e `{ "B", "voltar" }`.
- [ ] **Step 4:** suíte passa; capturas com `LEITOR_DICIONARIOS=.dicionarios tools/screenshot.sh consulta
  "<ações até R3>"` num livro de demonstração, em português e em inglês; conferir que cabe em 640×480.
- [ ] **Step 5: Commit** `feat: R3 consulta o dicionário, com a nota no mesmo painel`

### Task 9: Palavras consultadas

**Files:**
- Create: `app/lib/vocab.lua`
- Modify: `app/ui/lookup_screen.lua` (chama `onFound`), `app/ui/reader_screen.lua` (carrega e grava a lista do
  livro), `app/ui/navigate_screen.lua` (aba `"palavras"` depois de `"marcas"`)
- Test: `tests/test_vocab.lua` (novo), `tests/test_navigate.lua`

**Interfaces:**
- Consumes: `bookmarks.lua` como modelo de arquivo e de exportação; `navigate_screen.place(book, i)`.
- Produces: `vocab.load(dataDir, key) → list`; `vocab.add(list, { head, word, lang, index, time }) → item` (mesmo
  `head` e `lang` atualiza `time`, `index`, `word` e soma `count`); `vocab.remove(list, k)`;
  `vocab.save(dataDir, key, list, info)` com `info = { title, author, label = function(i), firstSense =
  function(item) }` grava os dados e `dados/palavras/<título>.txt` com linhas `"verbete — 1ª acepção — p. 89"`;
  `reader.vocab` (lista do livro aberto), `reader:saveVocab()`.

- [ ] **Step 1: Write the failing tests:** `"palavras: consultar de novo atualiza sem repetir"`, `"palavras: exporta
  texto"`, `"palavras: apagar"`, e em `test_navigate.lua` `"navegar: aba Palavras abre a consulta com A e apaga com X"`.
- [ ] **Step 2:** falham.
- [ ] **Step 3:** implementar; linha da aba: verbete (e a palavra do livro entre parênteses, se diferente), à direita
  `place(book, index) .. " · " .. os.date("%d/%m", time)`; vazio: `"Nenhuma palavra consultada. R3 consulta a palavra
  na tela."`.
- [ ] **Step 4:** suíte passa.
- [ ] **Step 5: Commit** `feat: palavras consultadas na aba Palavras e em texto`

### Task 10: Instalador leva os dicionários; README e créditos

**Files:**
- Modify: `instalar-no-cartao.sh`, `tests/test_instalar.sh`, `README.md`, `THIRD_PARTY_NOTICES.md`
- Create: `app/dicionarios-LEIAME.txt` (copiado como `dicionarios/LEIAME.txt` no cartão)

**Interfaces:**
- Produces: opção `--dicionarios DIR` (padrão: `$AQUI/.dicionarios` se existir); copia `*.idx *.fold *.dat` e o LEIAME
  para `ports/leitor-rsvp/dicionarios/` com `rsync -rt --modify-window=2` (sem `--delete`); o rsync do app ganha
  `--exclude dicionarios/`; a conta de espaço inclui os dicionários; a verificação compara com `cmp`; sem dicionários,
  imprime `"Sem dicionários (rode tools/dicionario.py; veja o README)."` e segue.

- [ ] **Step 1:** em `test_instalar.sh`, caso novo: `--dicionarios` com três arquivos falsos → existem no destino;
  segunda instalação sem `--dicionarios` não apaga a pasta; sem a pasta, a mensagem aparece.
- [ ] **Step 2:** falha.
- [ ] **Step 3:** implementar. README: seção "Dicionário" (baixar os `.df.bz2` de reader-dict.com, comando de
  conversão, instalar) e linhas novas nas tabelas de botões. THIRD_PARTY_NOTICES: reader.dict, Wikcionário, CC BY-SA
  4.0, arquivos gerados são adaptação sob a mesma licença e não estão no repositório.
- [ ] **Step 4:** `bash tests/test_instalar.sh` → `instalador ok`.
- [ ] **Step 5: Commit** `feat: instalador copia os dicionários`

### Task 11: Energia — suspensão do ArkOS, descanso, acordar e desligar

**Files:**
- Create: `app/lib/power.lua`
- Modify: `app/abrir.sh`, `tests/test_launch.sh`, `app/main.lua`, `app/ui/app.lua` (`App:wake(info)` chama
  `wake` de todas as telas), `app/ui/reader_screen.lua` (`wake`, `ctx.readingNow`), `app/lib/store.lua`
  (`sleepAfter = "sistema"`, `poweroffAfterH = 12`), `app/ui/settings_screen.lua` (aba Sistema)
- Test: `tests/test_power.lua` (novo), `tests/test_ui.lua`

**Interfaces:**
- Consumes: `ctx.battery:charging()/full()/sleptFor()/refresh()` (Task 2), `ctx.brightness` (`raw`, `step`; ganhar
  `B:set(value)` para voltar ao valor exato).
- Produces:
  - `power.new({ run, cfg, timeoutFile = "/home/ark/.config/.TIMEOUT", rtc = "/sys/class/rtc/rtc0" }) → P`
  - `P:frame(nowMs, wallS) → { slept = segundos }|nil` (diferença ≥ `power.WAKE_GAP_S = 10`).
  - `P:activity(nowMs) → boolean` (true se estava escurecido: o evento deve ser engolido).
  - `P:tick(nowMs, wallS, { reading = bool, charging = bool }) → "dim"|"undim"|"sleep"|"poweroff"|nil`.
  - `P:timeoutMs() → ms|nil` (`"sistema"` lê o arquivo; sem arquivo 10 min; `"nunca"` → nil).
  - `P:suspend()`, `P:poweroff()`, `P:armAlarm(wallS)`, `P:clearAlarm()`, `P:hasRtc() → boolean`.
  - Constantes: `power.DIM_BEFORE_MS = 30000`, `power.ALARM_EVERY_MS = 60000`, `power.POWEROFF_MARGIN_S = 120`.
  - `abrir.sh`: antes do LÖVE, `systemctl is-active --quiet autosuspend` → `sudo -n systemctl stop autosuspend` e
    `AUTOSUSP=1`; depois do LÖVE (sempre, mesmo com erro), `sudo -n systemctl start autosuspend` se `AUTOSUSP=1`.

- [ ] **Step 1: Write the failing tests** (`tests/test_power.lua`, `run` falso que anota comandos):
  - `"acorda: relógio de parede pulou"`: `frame(1000, 100)`, `frame(1016, 100.016)` → nil; `frame(1032, 3700)` →
    `{ slept ≈ 3600 }`.
  - `"não dorme lendo; escurece 30 s antes; dorme no tempo"`: `sleepAfter = 5` (min); lendo por 10 min sem botão →
    nunca `"dim"`; pausado: em `t = 270 s` → `"dim"`, em `300 s` → `"sleep"`.
  - `"carregando só escurece"`: `charging = true` → `"dim"`, nunca `"sleep"`.
  - `"botão no escuro volta o brilho e é engolido"`: depois de `"dim"`, `activity()` → true e o próximo `tick` →
    `"undim"`.
  - `"suspensão que falha não vira laço"` (Review Focus 3): `run` devolve false para `systemctl suspend`; depois do
    `"sleep"`, o próximo `"sleep"` só sai depois de mais 5 min.
  - `"igual ao sistema lê o .TIMEOUT"`: arquivo com `7` → `timeoutMs() == 420000`; sem arquivo → `600000`.
  - `"despertador regravado a cada minuto e desliga depois de dormir demais"`: com RTC falso (pasta com `wakealarm`),
    `tick` grava `echo 0` e `wallS + 12*3600` via `sudo -n tee`; `frame` com `slept = 12*3600 - 60` → próximo `tick`
    → `"poweroff"`; `slept = 3600` → nil.
  - `"sem RTC, sem desligar e sem a linha de ajuste"`.
  - `test_ui.lua`: `"leitura: acordar pausa a leitura e mostra o contexto na hora"`: lendo, `r:wake({ slept = 600 })`
    → pausada e `r.forceContext == true` (o `draw` usa isso no lugar de `pausedFor >= RESUME_CONTEXT_MS`).
- [ ] **Step 2:** falham.
- [ ] **Step 3:** implementar `power.lua`. No `main.lua`, `love.update`: `local woke = power:frame(t, os.time())`;
  com `woke`, `ctx.battery:sleptFor(woke.slept)`, `ctx.battery:refresh()`, `app:wake(woke)`; cada evento de entrada
  chama `power:activity(t)` e, se devolver true, o evento não vai para a tela; `power:tick(...)` → `"dim"` guarda
  `brightness:raw()` e põe no mínimo; `"undim"` volta; `"sleep"` grava (as telas recebem `cover` não — chamar
  `app:saveAll()` que roda `save` do leitor e `stats:save()`), volta o brilho e `power:suspend()`; `"poweroff"` grava e
  `power:poweroff()`. `love.quit` chama `power:clearAlarm()`. `ctx.readingNow` é atualizado pelo `reader_screen` a cada
  `update` (`false` no `leave`).
- [ ] **Step 4:** `abrir.sh` e `tests/test_launch.sh`: caso novo com `PATH` contendo `systemctl` falso (is-active → 0,
  anota stop/start) e `sudo` falso (tira `-n`, executa) → anota `stop` antes e `start` depois do love falso, inclusive
  com o love falso saindo com 3; sem serviço ativo, nenhum `stop`.
- [ ] **Step 5:** suíte e `bash tests/test_launch.sh` passam.
- [ ] **Step 6: Commit** `feat: descanso do leitor, acordar pausado e desligar depois de dormir demais`

### Task 12: Repouso sem desenhar

**Files:**
- Modify: `app/main.lua` (`love.run` próprio), `app/ui/app.lua` (`App:busy(now)`), telas que animam sem botão
  (`reader_screen`, `loading_screen`, `library_screen`, `settings_screen`, `image_screen`, `lookup_screen`)
- Test: `tests/test_ui.lua`

**Interfaces:**
- Produces: método opcional `screen:busy(now) → boolean`; `App:busy(now)` = topo ocupado ou toast/level ativo
  devolvido pela tela; `love.run` desenha todo quadro se `app:busy(now)`, senão processa eventos a cada 30 ms
  (`love.timer.sleep(0.03)`) e desenha só depois de um evento, quando `app:busy` mudar, ou 1 s depois do último
  desenho.
- Ocupado: leitor lendo, espiando, com toast/level/aviso de página/cartão de capítulo/contexto pendente ainda por
  aparecer (`pausedFor < RESUME_CONTEXT_MS`); biblioteca com fila de capas; carregando; ajustes com prévia rodando;
  imagem com movimento segurado.

- [ ] **Step 1: Write the failing tests:** `"app: ocupado segue a tela do topo"`, `"leitura: ocupada lendo e com aviso;
  parada e sem aviso, não"`, `"biblioteca: ocupada enquanto gera capas"`.
- [ ] **Step 2:** falham.
- [ ] **Step 3:** implementar o `love.run` baseado no padrão do LÖVE 11 (eventos, `love.update(dt)`, desenho
  condicional, `love.graphics.present`), mantendo `love.quit` e o fluxo de captura de tela (`LEITOR_SCREENSHOT`
  conta quadros desenhados: com repouso, forçar `busy` enquanto houver ações ou captura pendente).
- [ ] **Step 4:** suíte passa; `tools/screenshot.sh` de três telas continua gerando as capturas (biblioteca, leitura
  pausada, ajustes); no PC, `top` mostra o processo perto de 0% de CPU parado na leitura pausada.
- [ ] **Step 5: Commit** `feat: repouso sem desenhar quando nada muda`

### Task 13: Ligar direto no leitor

**Files:**
- Create: `app/lib/boothook.lua`, `tests/fixtures/arkos/emulationstation.sh` (sintético: mesma estrutura do original —
  teste do botão com `evtest`, `if ... then` do BaRT, `else`, linha `  esdir="$(dirname $0)"`, laço do ES — sem
  copiar o script do ArkOS)
- Modify: `app/main.lua` (`--boot`), `app/lib/store.lua` (`bootMode = "es"`), `app/ui/settings_screen.lua` (linha
  com `after`)
- Test: `tests/test_boothook.lua` (novo), `tests/test_ui.lua`

**Interfaces:**
- Produces:
  - `boothook.SCRIPT = "/usr/bin/emulationstation/emulationstation.sh"`, `boothook.CONF =
    "/home/ark/.config/leitor-rsvp-boot"`, `boothook.BEGIN = "# leitor-rsvp: início"`, `boothook.END =
    "# leitor-rsvp: fim"`, `boothook.ANCHOR = '^%s*esdir="%$%(dirname %$0%)"'`.
  - `boothook.render(text, abrirPath) → newText|nil, erro` (insere o bloco antes da âncora; nil se não achar a âncora
    ou ela estiver fora de um `else`); `boothook.strip(text) → textSemBloco`.
  - `boothook.status(opts) → "ligado"|"desligado"|"sem-ponto"`.
  - `boothook.apply(mode, opts) → ok, msg` com `opts = { script, conf, abrir, run }`; `mode` em `"es"`,
    `"livro"`, `"biblioteca"`. Liga: backup `script .. ".antes-leitor-rsvp"` se não existir, grava `conf` com
    `mode=<modo>\nabrir=<caminho>\n`, escreve `script` atomicamente (tmp + `mv`, mesmo modo; com `sudo -n` se não
    puder escrever). Desliga: `strip`, apaga `conf`.
  - Bloco inserido (texto exato):
    ```bash
    # leitor-rsvp: início
    if [ -f /home/ark/.config/leitor-rsvp-boot ] && [ ! -e /dev/shm/leitor-rsvp-boot ]; then
      touch /dev/shm/leitor-rsvp-boot
      leitor_abrir="$(sed -n 's/^abrir=//p' /home/ark/.config/leitor-rsvp-boot)"
      [ -f "$leitor_abrir" ] && bash "$leitor_abrir" --boot
    fi
    # leitor-rsvp: fim
    ```
  - `main.lua`: argumento `--boot` → `ctx.boot = true`; com `bootMode == "livro"` e `cfg.lastBook` existindo em
    `books/`, empurra a biblioteca e por cima `loading_screen` do livro (não `direct`). A cada abertura com
    `bootMode ~= "es"` e `status == "desligado"`, reaplica e mostra uma vez `"O leitor voltou a abrir ao ligar"`.

- [ ] **Step 1: Write the failing tests:** `"gancho: insere antes do laço do ES e tira igual ao original"`
  (`strip(render(x)) == x`); `"gancho: aplicar duas vezes não duplica"`; `"gancho: sem a âncora não mexe"` (Review
  Focus 4); `"gancho: bloco não roda se o abrir.sh sumiu"` (rodar o bloco com `bash` num ambiente com `conf` em pasta
  temporária — o teste troca os caminhos fixos por variáveis só no teste, ou roda `bash -n` + confere o `[ -f`);
  `"gancho: desligar apaga a configuração e o bloco"`; `"gancho: guarda o original uma vez"`; em `test_ui.lua`,
  `"ajustes: Ao ligar o console chama o gancho"` com `ctx.boothook` falso.
- [ ] **Step 2:** falham.
- [ ] **Step 3:** implementar; a linha do ajuste: `choiceRow("Ao ligar o console", "bootMode", { { "es",
  "EmulationStation" }, { "livro", "Leitor: último livro" }, { "biblioteca", "Leitor: biblioteca" } })` com
  `after = function(ctx, cfg)` que chama `boothook.apply` e mostra o resultado em toast (`settings_screen` passa a
  chamar `row.after` depois de `change`).
- [ ] **Step 4:** suíte passa.
- [ ] **Step 5: Commit** `feat: opção de ligar o console direto no leitor`

### Task 14: Data e hora

**Files:**
- Create: `app/lib/clock.lua`, `app/ui/clock_screen.lua`
- Modify: `app/ui/settings_screen.lua` (linha `{ label = "Data e hora", action = "relogio" }`), `app/main.lua`
  (aviso de ano < 2025, uma vez por sessão, `message_screen` com A abrindo a tela)
- Test: `tests/test_clock.lua` (novo), `tests/test_ui.lua`

**Interfaces:**
- Produces:
  - `clock.ZONES = { { "America/Sao_Paulo", "Brasília" }, { "America/Noronha", "Fernando de Noronha" },
    { "America/Manaus", "Manaus" }, { "America/Rio_Branco", "Rio Branco" }, { "Europe/Lisbon", "Lisboa" },
    { "America/New_York", "Nova York" }, { "Europe/London", "Londres" }, { "Etc/UTC", "UTC" } }`, filtrados por
    `clock.available(zoneinfoDir)`.
  - `clock.currentZone(localtimePath) → id` (lê o link: `readlink` via `io.popen`, tira o prefixo
    `/usr/share/zoneinfo/`).
  - `clock.epochFor(fields, zone) → epoch|nil` usando `TZ=<zona> date -d "AAAA-MM-DD HH:MM:00" +%s` por `io.popen`.
  - `clock.apply({ epoch, zone, oldZone }, run, opts) → ok, msg`: comandos na ordem (fuso, `date -s @epoch`,
    `hwclock -w` se `opts.rtcDev` existir); nada roda se o fuso não existir em `opts.zoneinfo`; ao mudar o fuso, chama
    `clock.useZone(zone)` (FFI `setenv("TZ", ":" .. zoneinfo .. "/" .. zone, 1)` e `tzset()` em `pcall`).
  - `clock.looksWrong(year) → year < 2025`.
  - Tela: campos `{ "dia", "mes", "ano", "hora", "minuto", "fuso" }`; ↑/↓ campo, ←/→ valor (com repetição; dia limitado
    ao mês), A aplica, B sai; linha "Em UTC: dd/mm/aaaa hh:mm".

- [ ] **Step 1: Write the failing tests:** `"relógio: epoch por fuso"` (`epochFor({2026,11,29,21,0}, "America/Sao_Paulo")
  == epochFor({2026,11,30,0,0}, "Etc/UTC")`); `"relógio: comandos na ordem"` (lista do `run` falso: `ln -sf`,
  `date -s @...`, `hwclock -w`); `"relógio: fuso inexistente não muda nada"` (Review Focus 5); `"relógio: date falhando
  avisa e para"`; `"relógio: ano antes de 2025 parece errado"`; em `test_ui.lua` `"data e hora: ←/→ mudam e o dia
  respeita o mês"` (31/01 → mês 2 → dia 28 em 2027, 29 em 2028).
- [ ] **Step 2:** falham.
- [ ] **Step 3:** implementar. Mensagens: `"Hora ajustada"`; com fuso novo, `"Hora ajustada. O EmulationStation usa o
  fuso novo depois de reiniciar."`; falha: `"Não foi possível ajustar a hora (sem permissão)."`.
- [ ] **Step 4:** suíte passa.
- [ ] **Step 5: Commit** `feat: ajustar data, hora e fuso do sistema pelo leitor`

### Task 15: Diagnóstico

**Files:**
- Create: `app/lib/diag.lua`, `app/ui/diag_screen.lua`
- Modify: `app/ui/settings_screen.lua` (linha `{ label = "Diagnóstico", action = "diagnostico" }`), `app/main.lua`
  (grava `diag.lines(ctx)` no log ao abrir)
- Test: `tests/test_diag.lua` (novo)

**Interfaces:**
- Consumes: `ctx.battery`, `clock.currentZone`, `power:hasRtc()`, `power:timeoutMs()`, `boothook.status`,
  `ctx.dictionaries`.
- Produces: `diag.lines(ctx, opts) → { "Bateria: 62% · Discharging · 3,78 V", "Estimativa: ~5 h", "Hora local: ...",
  "UTC: ...", "Fuso: America/Sao_Paulo", "RTC: 29/11/2026 23:59:01" | "RTC: não encontrado", "Suspensão do sistema:
  5 min, parada pelo leitor", "Ligar no leitor: desligado", "Dicionários: pt (542 mil chaves), en (...)" }`;
  `diag_screen` rola o texto; com RTC, A = "Testar despertador": arma o RTC para +60 s e chama `power:suspend()`; no
  `wake`, mostra `"Acordou sozinho depois de 61 s"` ou `"Acordou pelo botão depois de N s"` (sozinho = 50–120 s).

- [ ] **Step 1: Write the failing tests:** `"diagnóstico: linhas com bateria, hora, fuso e RTC"` (sysfs e RTC falsos);
  `"diagnóstico: teste do despertador arma +60 s"` (comandos do `run` falso); `"diagnóstico: resultado do teste"`.
- [ ] **Step 2:** falham.
- [ ] **Step 3:** implementar.
- [ ] **Step 4:** suíte passa.
- [ ] **Step 5: Commit** `feat: tela de diagnóstico`

### Task 16: Fechamento

**Files:**
- Modify: `README.md` (botões, ajustes novos, energia, ligar no leitor, data e hora), `docs/img/` (capturas novas
  geradas com livros de demonstração), `app/ui/controls_screen.lua` (se ainda faltar algo)

- [ ] **Step 1:** rodar tudo: `source tools/env.sh && luajit tests/run.lua && bash tests/test_launch.sh && bash
  tests/test_instalar.sh && bash tests/test_dicionario.sh` → tudo ok, sem falhas.
- [ ] **Step 2:** capturas: consulta (pt e en), cursor na página, bateria pausada com raio (status falso), data e hora,
  diagnóstico; conferir cada PNG.
- [ ] **Step 3:** conferir o antiobjetivo de ritmo: `git diff main -- app/lib/pacing.lua` vazio.
- [ ] **Step 4: Commit** `docs: README e capturas da rodada 3`
- [ ] **Step 5:** revisão final da branch inteira (subagente revisor ou autorrevisão), antes de instalar no cartão.
