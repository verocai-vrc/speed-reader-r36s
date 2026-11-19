# Rodada 2: o leitor do dia a dia — design

Data: 2026-11-19. Branch: `feat/rodada-2` (a partir da `main`).
O Arthur aprovou todas as ideias do brainstorm da rodada 2 e pediu para planejar e implementar ("plan and implement
them!"). O "como" ficou comigo; as decisões abaixo são minhas, salvo onde está escrito o contrário.

## 1. Intenção

O R36S está **substituindo um Kindle** que o Arthur não tem mais. O leitor deixa de ser um experimento e vira o
aparelho de leitura do dia a dia: livros longos, leitura na cama, notas de não ficção, voltar ao livro depois de
dias. Tudo o que o Kindle dá de graça e o leitor ainda não dá entra nesta rodada: notas, marcadores, ir para a
página, biblioteca com capas, estatísticas, timer, brilho.

## 2. Objetivos

1. **Leitura:** notas por botão, cartão de capítulo, espiar o parágrafo segurando X, contexto ao retomar, início
   suave, repetir a frase mais devagar, palavras longas divididas, itálico, tabelas, modo "segurar A para ler".
2. **Navegação:** menu Navegar (Y) com Capítulos, Marcas, Imagens e Ir para; marcadores com exportação em texto.
3. **Biblioteca:** seções Lendo / Novos / Terminados, autor e tempo restante, capas, detalhes do livro.
4. **Ajustes e aparência:** ajustes em abas, prévia do ritmo ao vivo, mapa dos botões, tema noturno pelo relógio,
   brilho no livro, aviso de bateria fraca.
5. **Hábitos:** resumo da sessão, timer de leitura, estatísticas.
6. **Fora do app:** capas e dados dos livros no EmulationStation; conversão de outros formatos na instalação.

## 3. Fora do escopo

- As três regras pendentes da rodada 1 (imagens do começo, anúncios "Leia também", regra dos 80%): são decisões do
  Arthur e não mudam aqui.
- Itálico com fonte de verdade (exigiria baixar arquivos de fonte): usamos itálico sintético (inclinação).
- Negrito, sublinhado, cores do livro. Busca no texto. Dicionário. PDF.
- Notas em TXT e .rsvp (esses formatos não têm notas).

## 4. Antiobjetivos (fracasso mesmo que "funcione")

- **Mudar o ritmo das palavras.** `pacing.wordDurationMs` não muda e o teste de paridade passa sem alteração. Tudo o
  que é novo (cartão de capítulo, início suave, repetição lenta, timer) acontece fora da fórmula: pausa somada por
  fora, ou outro valor de ppm passado à mesma fórmula.
- **Perder ou deslocar o progresso** de um livro em leitura. Mudanças no fluxo de palavras (tabelas) passam pela
  correção de progresso que já existe (`relocate`).
- **Mudar as palavras dos livros sem tabela.** Itálico e notas usam marcas invisíveis que saem antes de a palavra
  existir: a lista de palavras de um livro sem tabela de dados fica idêntica à da versão atual.
- **Quebrar o EmulationStation:** o `gamelist.xml` é mesclado (favoritos, contagem de jogadas e o resto ficam), com
  cópia de segurança da primeira versão, e escrita atômica.
- **Prender o leitor numa tela** ou mudar o Select+Start (sair para o ES).
- **Travar a biblioteca** gerando capas: no máximo uma capa por quadro, e um livro que falha não é tentado de novo.

## 5. Restrições

As mesmas da rodada 1 (LÖVE 11.4, RK3326, 640×480, `luajit tests/run.lua`, fixtures geradas, livros com direito
autoral fora do repositório). Novas:
- O instalador faz `rsync --delete --exclude dados/` em `ports/leitor-rsvp/`: tudo o que o app grava fica em `dados/`.
- O ES lê `books/gamelist.xml` quando ele existe na pasta do sistema (antes de `~/.emulationstation/gamelists/`).
- Fontes só regulares: o itálico é desenhado com cisalhamento (`kx`) no `love.graphics.print`.

## 6. Botões

### 6.1 Na leitura

| Botão | Ação |
|---|---|
| A | ler e pausar (como hoje); no modo "Segurar para ler", ler só enquanto A está apertado |
| ↑ / ↓ | ppm (como hoje) |
| ← / → | frase anterior e seguinte (como hoje) |
| L1 / R1 | parágrafo (como hoje) |
| L2 / R2 | capítulo (como hoje) |
| X | **toque:** visão de página (como hoje, mas abre ao soltar). **Segurar ≥ 350 ms:** espiar o parágrafo enquanto segura; ao soltar, volta e continua lendo se estava lendo |
| Y | **Navegar** (Capítulos · Marcas · Imagens · Ir para) |
| Start | ajustes |
| B | voltar (como hoje) |
| Select (toque) | marcar ou desmarcar a frase atual |
| Select (segurar ≥ 600 ms) | mapa dos botões enquanto segura |
| Select + ↑ / ↓ | brilho |
| Select + Start | sair para o ES (como hoje) |
| R3 (clicar o analógico direito) | abrir a nota da frase atual ou da anterior |
| L3 (clicar o analógico esquerdo) | repetir a frase atual mais devagar |

O toque do Select age **ao soltar** e só se nenhum outro botão foi apertado junto. Ele espera 500 ms antes de
marcar: se o Start vier nesse tempo, é a saída (Select, depois Start), e nada é marcado.

Teclado no PC: `n` = R3, `v` = L3, `F1` = Select (como hoje).

### 6.2 Nas listas (Navegar, biblioteca, ajustes)

↑/↓ escolhem; ←/→ pulam uma tela; **L1/R1 trocam de aba** (Navegar e ajustes); A confirma; B volta. Hoje L1/R1
pulam uma tela nas listas: passam a ser ←/→ (o mesmo que o ES faz).

## 7. Leitura

### 7.1 Notas
- **No EPUB:** as chamadas de nota que hoje somem (seção 8.2 da rodada 1) passam a deixar uma marca invisível no
  texto (caractere de uso privado U+E002 + número + U+E003). O `bookbuilder` tira a marca da palavra e registra a nota
  na palavra a que ela estava grudada; se a marca estava sozinha, na palavra anterior.
- **Texto da nota:** o bloco do livro que tem a âncora apontada pelo link (em qualquer documento). Se esse bloco é só
  o número (ex.: "81."), soma os blocos seguintes até achar outra âncora, um título, 3 blocos ou 2000 caracteres.
- **Links de volta não são notas:** uma chamada cujo destino é o `id` de outra chamada (o link "voltar" da seção de
  notas) não vira nota. `role="doc-backlink"` também não. Continuam fora do fluxo, como hoje.
- **Modelo:** `book.notes = { { at, label, text }, ... }` ordenado por `at`.
- **Na leitura:** enquanto a palavra com a chamada está na tela, um ponto pequeno na cor de destaque aparece no alto à
  direita da palavra (como um sobrescrito). Pausado, se a frase atual ou a anterior tem nota, a dica "R3 nota" entra
  na barra de dicas.
- **R3:** abre a **tela de nota** com as notas da frase atual e da anterior (da primeira dessas frases até a palavra
  atual), começando pela mais recente. Sem nota: aviso "Nenhuma nota nesta frase" por 1,5 s.
- **Tela de nota:** título "Nota 81", texto na fonte de leitura (24 px) com quebra de linha; ↑/↓ rolam; ←/→ outra
  nota da lista ("2 de 3"); A ou B voltam à leitura, pausada.
- **Visão de página:** as palavras com nota ganham o mesmo ponto; R3 abre as notas do parágrafo mostrado.

### 7.2 Cartão de capítulo
- Ajuste **"Cartão de capítulo"** (Sim/Não, padrão Sim). Ao **avançar** para a primeira palavra de um capítulo (que
  não seja o primeiro do livro), a sessão soma 1500 ms à duração dessa palavra e, nesses 1500 ms, a leitura desenha o
  cartão em vez da palavra: o título do capítulo (fonte de leitura, até 3 linhas) e, embaixo, "Capítulo 4 de 22 ·
  22 min" (tempo do capítulo no ppm atual).
- Saltos (frase, parágrafo, capítulo, Navegar) não mostram o cartão. Depois de imagens na virada, mostram.
- Ajuste **"Pausar no fim do capítulo"** (Sim/Não, padrão Não): ao avançar para um capítulo novo, a leitura pausa na
  primeira palavra e mostra o cartão parado, com "A continua".

### 7.3 Espiar (segurar X)
Segurar X por 350 ms pausa a leitura e desenha, por cima, o parágrafo atual como na visão de página (fonte 24, a
palavra atual destacada, rolado para que ela apareça). Soltar X fecha e, se estava lendo, continua de onde estava.
Um toque curto em X abre a visão de página, como hoje.

### 7.4 Contexto ao retomar
Ajuste **"Contexto ao retomar"** (Sim/Não, padrão Sim):
- ao abrir um livro, a posição volta ao início da frase salva;
- pausado logo depois de abrir, ou pausado há 2 min ou mais, a frase anterior aparece acima da palavra, em cor
  apagada (fonte de leitura 22, até 3 linhas, as últimas se não couber);
- ao dar play depois de uma pausa de 2 min ou mais, a leitura volta ao início da frase atual.

### 7.5 Início suave
Ajuste **"Início suave"** (Sim/Não, padrão Não, para manter o comportamento do Nano). Depois de cada play, o ppm
efetivo começa em 80% do escolhido e sobe em linha reta até 100% em 5 s. A duração da palavra é
`pacing.wordDurationMs` com esse ppm efetivo (arredondado).

### 7.6 Repetir mais devagar (L3)
Volta ao início da frase atual (se já está no início, ao da anterior, como o ← do Nano) e lê essa frase a 75% do ppm,
uma vez. No fim dela volta ao ppm normal sem parar. O ppm salvo não muda. O rodapé mostra "devagar" enquanto dura.

### 7.7 Palavras muito longas
Ajuste **"Palavras longas demais"**: "Dividir" (padrão) ou "Diminuir" (como hoje). Com "Dividir", a palavra que não
cabe em 600 px no tamanho escolhido aparece em pedaços que cabem, com hífen no fim de cada pedaço menos o último
(se a palavra já tem hífen, o corte prefere o hífen). Cada pedaço fica `duração / pedaços` na tela; a letra de foco
é calculada para cada pedaço. Pausado, a palavra aparece inteira e diminuída, como hoje. A duração da palavra não muda.

### 7.8 Itálico
`<em>`, `<i>`, `<cite>`, `<dfn>` e `<var>` deixam marcas invisíveis (U+E000 abre, U+E001 fecha, com contagem de
aninhamento). O `bookbuilder` tira as marcas e marca a palavra como itálica se ela começa dentro do trecho ou se o
trecho abre dentro dela. O modelo guarda faixas `book.italic = { { first, last }, ... }`; `Book:isItalic(i)`.
A leitura e a visão de página desenham essas palavras inclinadas (`kx = -0.2`, em torno do meio da linha).
Legendas, títulos e notas saem sem as marcas.

### 7.9 Tabelas
- Uma tabela é **de dados** quando tem pelo menos 2 linhas com pelo menos 2 células cada. Ela sai do fluxo de
  palavras e vira uma parada, como uma imagem: entra em `book.images` com `kind = "table"`, `rows` (lista de linhas,
  cada uma uma lista de textos) e a legenda (`<caption>`, ou o bloco de legenda vizinho, como nas imagens).
- Tabela de 1 coluna ou de 1 linha (tabela de layout) continua no fluxo, como hoje.
- **Tela de tabela:** grade com linhas finas, cabeçalho (`th` ou primeira linha) em destaque, colunas com largura
  pelo conteúdo (no máximo 280 px, com quebra de linha). Direcional ou analógico rolam; L1/R1 mudam o tamanho da letra
  (14, 18, 22); A e B fazem o mesmo que na tela de imagem. Rodapé "Tabela N de M" (contando só tabelas não, contando
  imagens e tabelas juntas: a numeração é a da lista de paradas).
- O ajuste "Mostrar imagens" vale também para tabelas e passa a se chamar **"Parar em imagens e tabelas"**.

### 7.10 Segurar A para ler
Ajuste **"Botão A"**: "Ler e pausar" (padrão) ou "Segurar para ler". No segundo, apertar A começa a ler e soltar
pausa na hora (sem esperar o fim da frase). A entrada passa a mandar eventos de soltar para a tela.

## 8. Navegação

### 8.1 Menu Navegar (Y)
Tela com abas no cabeçalho: **Capítulos · Marcas · Imagens · Ir para** (L1/R1 trocam; abre em Capítulos, ou na última
aba usada nesta sessão). Abas vazias mostram um texto curto ("Nenhuma marca. Select marca a frase atual.").

- **Capítulos:** como hoje, mais o rótulo da página do início (quando o livro tem páginas impressas ou escaneadas) e o
  tempo de leitura do capítulo no ppm atual ("12 min"). Capítulos já lidos (antes do atual) ficam apagados.
- **Marcas:** as marcas do livro na ordem do texto: rótulo da página (ou %), data e o começo da frase. A vai até
  ela; X apaga (sem confirmação; o aviso "Marca apagada" aparece).
- **Imagens:** todas as paradas (imagens e tabelas) com o número, a legenda (ou "Imagem 12" / "Tabela 3") e a página.
  A abre a tela de imagem (ou de tabela) com a lista inteira a partir dela: ←/→ passam de uma para outra, X vai até
  aquele ponto do texto, B volta ao Navegar.
- **Ir para:** um número grande com cursor de dígito (↑/↓ mudam o dígito, ←/→ movem o cursor), X alterna entre
  **Página** e **Porcentagem** (Página só aparece se o livro tem páginas), A vai. Página N: a página com rótulo N; sem
  ela, a primeira página com rótulo numérico maior que N. Porcentagem P: a palavra `ceil(P/100 × total)`, recuada
  para o início da frase.

### 8.2 Marcadores
- Uma marca é o início de uma frase: `{ index, created, text }` (texto: a frase, até 60 palavras).
- Select (toque) marca a frase atual; se ela já está marcada, desmarca. Aviso "Marcado" / "Marca removida".
- Uma fita pequena (forma desenhada) aparece no canto superior direito da leitura quando a frase atual está marcada.
- Guardadas em `dados/marcas/<chave>.txt` (formato do `store`, uma linha por marca) e exportadas, a cada mudança, em
  `dados/marcas/<título do livro>.txt`, legível no PC:

```
Marcas — História da China (Michael Wood)

p. 89 · 19/11/2026 21:30
A frase marcada inteira…
```

## 9. Biblioteca

- **Seções:** "Continuar: <último livro>" no topo (como hoje), depois os cabeçalhos **Lendo** (com progresso, por
  leitura mais recente), **Novos** (sem progresso, por título) e **Terminados** (marcados como lidos ou que chegaram
  ao fim, por leitura mais recente). Cabeçalhos não são selecionáveis. Seção vazia não aparece.
- **Linha do livro** (60 px): capa pequena (40×56) à esquerda; título; embaixo, em letra menor, o autor e
  "faltam 3h10" (ou "novo", ou "lido em 19/11"). À direita, a porcentagem. O progresso guarda `author`,
  `remainingMs` e `finished` para isso.
- **Capas:** `lib/covers.lua` acha a capa do EPUB (`meta name="cover"`, item `cover-image`, documento de capa do
  `guide`; senão a primeira imagem do primeiro documento), decodifica, reduz para 120×170 (proporção mantida, sem
  cortar) e grava `dados/capas/<chave>.png`. A biblioteca gera **uma capa por quadro**, só para livros sem arquivo;
  se falhar, grava `dados/capas/<chave>.sem` e não tenta mais. TXT, .rsvp e EPUB sem capa ganham uma capa desenhada:
  retângulo na cor de destaque do tema com as iniciais do título.
- **Detalhes (X num livro):** capa grande, título, autor, formato, palavras, capítulos, páginas, imagens, lido %,
  tempo restante, última leitura. Ações: **Ler** (A), **Recomeçar do início**, **Marcar como lido / não lido**.
  Livro nunca aberto: mostra só título, formato e tamanho do arquivo, com "Abra o livro para ver os detalhes".
- **Y na biblioteca:** Estatísticas.

## 10. Ajustes e aparência

### 10.1 Ajustes em abas
Abas **Leitura · Ritmo · Tela · Sistema** (L1/R1):
- **Leitura:** Botão A pausa · Botão A · Contexto ao retomar · Início suave · Cartão de capítulo · Pausar no fim do
  capítulo · Parar em imagens e tabelas · Timer de leitura.
- **Ritmo:** Pausa na pontuação · Palavras longas · Palavras complexas · Pausa na virada de página.
- **Tela:** Tamanho da fonte · Fonte · Tema · Tema noturno · Noite começa · Noite termina · Destacar letra de foco ·
  Posição da letra de foco · Guias · Palavras vizinhas na pausa · Palavras longas demais · Rodapé · Mostrar capítulo ·
  Mostrar progresso · Mostrar bateria e hora.
- **Sistema:** Botões (abre o mapa) · Capas no EmulationStation · Remover sistema Livros.

### 10.2 Prévia do ritmo ao vivo
Na aba Ritmo, a prévia lê sem parar a frase "Ele parou, olhou — e disse: inacreditável! Depois, com calma, seguiu
em frente." no ppm atual, com o ritmo de verdade (uma sessão sobre um livro de uma frase, recomeçando 600 ms depois
do fim). Nas outras abas, a prévia continua a palavra parada de hoje.

### 10.3 Mapa dos botões
Desenho do console com formas (corpo, tela, direcional, ABXY, analógicos, L1/L2/R1/R2, Select/Start) e o nome da
ação de cada botão na leitura. Aparece enquanto se segura o Select na leitura, e pelo item "Botões" dos ajustes
(qualquer botão fecha).

### 10.4 Tema noturno
Ajustes "Tema noturno" (Desligado ou um dos 14 temas; padrão Desligado), "Noite começa" (18h a 23h, padrão 21h) e
"Noite termina" (5h a 9h, padrão 7h). Entre o começo e o fim, o app usa o tema noturno em todas as telas. A hora é
lida no máximo uma vez por minuto.

### 10.5 Brilho
`lib/brightness.lua` acha `/sys/class/backlight/*/` (o primeiro), lê `brightness` e `max_brightness` e grava o novo
valor direto ou, sem permissão, com `sudo -n tee`. Select+↑/↓ muda 10% (mínimo 5%). Aparece "Brilho 60%" com uma
barra por 1,5 s. Sem backlight (PC): "Brilho não disponível aqui".

### 10.6 Bateria fraca
Com a bateria descarregando (`status` = "Discharging"): aviso "Bateria em 10%" uma vez ao chegar a 10% e "Bateria em
5% — o progresso está salvo" a 5%, cada um por 4 s; o progresso é gravado nessa hora. O ícone da bateria fica na
cor de destaque abaixo de 15%.

## 11. Hábitos

- **Estatísticas** (`lib/stats.lua`, arquivo `dados/estatisticas.txt` no formato do `store`): por dia, tempo lendo
  (ms, só com a leitura andando, no máximo 1 s por quadro) e palavras lidas; por livro, a data em que terminou.
- **Tela de estatísticas** (Y na biblioteca): hoje (min e palavras), barras dos últimos 7 dias (minutos), total da
  semana, sequência de dias com pelo menos 1 min, ppm médio dos últimos 30 dias (palavras ÷ minutos), livros
  terminados (quantidade e os 5 últimos com data).
- **Resumo da sessão:** ao voltar da leitura para a biblioteca, se a sessão teve pelo menos 1 min de leitura, um
  cartão aparece por 4 s (ou até um botão): "Nesta leitura: 24 min · 7.200 palavras · cap. 3 → 5". Aberto direto pelo
  ES, não aparece (B sai na hora, como hoje).
- **Timer de leitura** (Desligado, 5, 10, 15, 20, 30, 45, 60 min; padrão Desligado): conta o tempo lendo desde que o
  livro foi aberto. Ao chegar, pede pausa no **fim do parágrafo** e mostra "20 min de leitura · A continua". Depois de
  continuar, a contagem recomeça.
- **Livro terminado:** chegar ao fim do livro grava `finished` no progresso e a data nas estatísticas.

## 12. Fora do app

### 12.1 Capas no EmulationStation
Ajuste "Capas no EmulationStation" (Sim/Não, padrão Sim). Ao sair da biblioteca ou do app, `lib/gamelist.lua` mescla
em `books/gamelist.xml` uma entrada por livro: `name` (título), `desc` ("Autor · 45% lido · faltam 3h10"),
`developer` (autor) e `image` (caminho absoluto de `dados/capas/<chave>.png`, quando existe). O resto de cada
`<game>` (favorito, contagem, última vez, nota) e os jogos que não são livros ficam. Antes da primeira escrita, se o
arquivo existia, ele é copiado para `gamelist.xml.antes-leitor-rsvp` (uma vez só). Limitação conhecida: o ES guarda o
gamelist na memória e pode regravá-lo ao sair; as capas novas aparecem depois de reiniciar o ES.

### 12.2 Conversão na instalação
`instalar-no-cartao.sh --livros` aceita também `.mobi`, `.azw3`, `.azw`, `.fb2`, `.docx` e `.odt`. Se o
`ebook-convert` (Calibre) existe no PC, converte cada um para EPUB numa pasta temporária e copia o EPUB; se não,
avisa e pula esses arquivos ("Instale o Calibre para converter MOBI/AZW3/FB2/DOCX").

## 13. Cache e progresso

- `CACHE_VERSION` passa a 3. Seções novas: notas (`at`, `label`, `text`), itálico (uma linha `first-last,...`) e, nas
  paradas, `kind` e `rows` (tabelas). `loadOldWords` lê as versões 1 e 2.
- O progresso ganha `author`, `remainingMs`, `finished`, `chapters`, `pagesLabel`, `images` (contagens para os
  detalhes). Livros abertos antes continuam funcionando: os campos novos são opcionais.

## 14. Verificação

1. `luajit tests/run.lua` passa, incluindo `test_parity.lua` sem mudança.
2. Testes novos com fixtures geradas: notas (calibre: `<a id><sup>`, backlink; EPUB 3: `noteref`/`footnote`), itálico
   (aninhado, palavra parcial, legenda), tabela de dados e de layout, lista de palavras idêntica num EPUB sem tabela
   (comparar com a versão anterior do parser).
3. Sessão: cartão de capítulo só ao avançar; início suave; repetição lenta volta ao normal; timer pausa no parágrafo;
   pausa por soltar A; duração das palavras idêntica com todos os ajustes novos desligados.
4. Telas: capturas com `tools/screenshot.sh` de cada tela nova, com o livro de exemplo e com os livros da Área de
   Trabalho (só localmente).
5. `gamelist.xml`: mescla preserva favoritos e jogos alheios; ida e volta.
6. Instalação: `--destino` numa pasta temporária com um `ebook-convert` falso no `PATH`.

## 15. Decisões minhas para o Arthur conferir

1. Mapa de botões da seção 6 (Select marca, R3 nota, L3 repete, segurar X espia, L1/R1 trocam abas).
2. Itálico sintético em vez de baixar fontes itálicas.
3. Padrões: início suave e "pausar no fim do capítulo" desligados; cartão de capítulo, contexto ao retomar e capas
   no ES ligados; palavras longas divididas.
4. Marcas exportadas em `ports/leitor-rsvp/dados/marcas/`.
5. Tabelas de dados saem do fluxo de palavras (o progresso desses livros é corrigido como na rodada 1).
