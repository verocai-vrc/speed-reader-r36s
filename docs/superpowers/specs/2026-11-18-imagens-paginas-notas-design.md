# Imagens, páginas e notas no Leitor RSVP: design

Data: 2026-11-18. Status: aguardando aprovação do Arthur.
Primeira rodada de melhorias depois do uso real do leitor no R36S. Base: branch `feat/leitor-rsvp` (versão instalada no console); trabalho na branch `feat/imagens-e-paginas`.

## 1. Intenção

O leitor já é usado para ler de verdade no console. A leitura de teste mostrou três problemas, todos ligados ao que o livro tem além das palavras:

1. **Imagens somem sem rastro.** No livro *História da China* (Michael Wood), a legenda com o nome de um imperador apareceu solta depois de um ponto final. Uma foto (estátua ou pintura) tinha sido perdida, e isso piorou a experiência.
2. **Números aparecem no meio do texto.** Na China, o Arthur viu números "de página" grudados nas palavras. Na verdade, são as 1007 **chamadas de nota** do livro (`humana”.¹` vira a palavra `humana”.1`). Além de poluir a leitura, elas quebram o ritmo: a 300 ppm essa palavra dura 276 ms em vez de 490 ms, porque a pausa de fim de frase se perde. A pausa "no fim da frase" e o ←/→ também não reconhecem essa frase. Na *Divina Comédia* (PDF escaneado), o número impresso da página está no fim do texto de 298 das 300 páginas conferidas.
3. **Não há noção de página.** O Arthur quer, como a pausa na pontuação (em ms), um aviso e uma pausa quando a página vira. Isso precisa funcionar nos três casos encontrados, porque não dá para saber o tipo do livro antes de abri-lo, e às vezes só existe aquela cópia.

Depois desta rodada, o repositório passa a ser publicado como **projeto próprio do Arthur**, com licença MIT e crédito ao RSVP Nano. Não será um fork.

## 2. O que foi encontrado nos livros do Arthur

Os livros estão na Área de Trabalho do PC e servem só para verificação local. São obras com direitos autorais e **não entram no repositório**.

| Livro | Páginas | Imagens | Observação |
|---|---|---|---|
| História da China | âncoras `id="page_N"` vazias (601, até p. 624), às vezes no meio da frase | 92; 71 delas num caderno de fotos (`part0038`), em `<div class="group">` | legenda em `<p class="caption">`, crédito em `<p class="captiona">© …`; sem `<figure>`; notas `<a href="…#endnote-081"><sup>1</sup></a>` |
| Tolkien (Fellowship) | âncoras `id="pN"` (508) | 22, 10 delas com ≥ 200 px (prováveis mapas) | gerado por pdftohtml |
| Philip K. Dick | âncoras `id="pN"` (87) | nenhuma | |
| Guerra dos Tronos | um arquivo por página escaneada, `<title>Page N</title>` (582) | uma foto da página impressa por arquivo (581, até 1751×2480) | sumário vazio: hoje a lista de capítulos tem 582 itens "Página N" |
| Divina Comédia | igual (788) | igual (788, até 2542×3293) | OCR deixou o número impresso no fim de cada página e os números de verso no meio do texto |
| Musashi, Camus | nenhuma marca | 10 e 2 | |

Nenhum deles usa `epub:type="pagebreak"` nem `page-list`, mas esse é o padrão do EPUB 3 e deve ser suportado.

## 3. Objetivos

1. **Imagens de conteúdo param a leitura e aparecem na tela**, com a legenda embaixo, zoom e movimento.
2. **Páginas nos três casos**: marcadas no EPUB, um arquivo por página escaneada e livros sem marca (página virtual).
3. **Aviso e pausa na virada de página**, ajustáveis em ms, como a pausa na pontuação.
4. **Limpeza do fluxo de palavras**: chamadas de nota, legendas e números de página impressos saem das palavras do RSVP.
5. **O progresso dos livros já começados continua no lugar certo** depois da mudança no processamento.
6. **Repositório próprio** com licença MIT, README e créditos.

## 4. Fora do escopo desta rodada

Estes itens ficam para a segunda rodada (brainstorm de novas features):

- Abrir o texto da nota com um botão. É a primeira candidata da próxima rodada; por isso as chamadas de nota são reconhecidas nesta rodada, mas só removidas.
- Ir para a página N; galeria de imagens fora da leitura.
- Números de verso da Divina Comédia e conserto do OCR (hifenização perdida, `vira--lata`).
- Páginas marcadas e imagens em TXT e .rsvp: esses formatos só ganham páginas virtuais.
- GIF animado e SVG vetorial desenhado.
- Publicar no GitHub e juntar as branches na `main`. Isso é decidido com o Arthur no fim da rodada (seção 10).

## 5. Antiobjetivos (fracasso mesmo que "funcione")

- **Mudar o ritmo das palavras.** A duração de cada palavra continua idêntica à do Nano, e o teste de paridade passa sem mudança. As pausas novas (página e imagem) acontecem **entre** as palavras, na sessão, e nunca dentro de `pacing.wordDurationMs`.
- **Parar em toda página de um livro escaneado.** A foto da página impressa nunca abre a tela de imagem.
- **Perder ou deslocar o progresso** de um livro em leitura.
- **Prender o leitor numa imagem.** A e B sempre saem da tela de imagem; Select+Start continua saindo do app.
- **Abrir livro mais devagar de forma perceptível.** Nos livros escaneados, as fotos das páginas não podem ser lidas inteiras durante o processamento.
- **Colocar livros com direitos autorais no repositório.**

## 6. Restrições

- LÖVE 11.4 no console (RK3326, 640×480); o mesmo app roda no PC com o LÖVE de `.ferramentas` (`source tools/env.sh`).
- O LÖVE decodifica PNG, JPEG, BMP e TGA. Não decodifica GIF, WebP nem SVG.
- O livro processado fica em cache (`dados/cache/*.lrsvp`, formato `LRSVP1`, `CACHE_VERSION = 1`). O progresso guarda `index`, `wpm`, `lastRead`, `title` e `count`, com a chave caminho + tamanho do arquivo.
- O zip é lido por `lib/zip.lua` (seek + inflate via zlib). Hoje `Archive:read` devolve a entrada inteira.
- A entrada só trata os gatilhos como eixo. O analógico esquerdo ainda não é lido.
- Os testes rodam com `luajit tests/run.lua`; as fixtures EPUB são geradas por `tools/build-fixtures.sh` a partir de pastas `*-src`.

## 7. Abordagens consideradas (decisão minha; o Arthur deixou o "como" comigo)

| | Como é | Por que sim ou não |
|---|---|---|
| **A** | **Listas de posições à parte no livro** (`pages`, `images`), cada item apontando para um índice de palavra, como os capítulos já fazem | Não muda a contagem de palavras, a paridade, a visão de página nem as palavras vizinhas. O ajuste "Mostrar imagens" não mexe no índice salvo. **Escolhida.** |
| B | Marcadores misturados às palavras (tokens especiais) | Mudaria a contagem e o índice das palavras. Afetaria o teste de paridade, a visão de página, as palavras vizinhas e o "fim de frase". Ligar e desligar imagens deslocaria o progresso. |
| C | Ler o XHTML na hora de mostrar | Exigiria abrir o zip no console a cada passo, sem cache. Lento e frágil. |

Correção do progresso (decisão minha): procurar no livro novo o trecho onde a leitura parou, usando as palavras do cache antigo. Sem cache antigo, usar a posição proporcional. Detalhes na seção 8.7.

## 8. O que está decidido

### 8.1 Modelo do livro

O `Book` ganha duas listas, ordenadas pela posição:

- `pages = { { first = <índice da 1ª palavra>, label = "89", kind = "impressa" | "escaneada" | "virtual" }, ... }`
- `images = { { at = <índice da palavra que vem depois da imagem>, path = <caminho no zip>, caption = <texto ou "">, credit = <texto ou ""> }, ... }`
  - `at` pode ser `#words + 1`, para uma imagem depois da última palavra.
  - Várias imagens podem ter o mesmo `at`. É o caso do caderno de fotos da China, já que as legendas saíram do fluxo.
  - Só entram em `images` as imagens que param a leitura (8.3). As demais não são guardadas.

`Book:pageOf(i)` e `Book:imagesAt(at)` seguem o padrão de `chapterOf`.

### 8.2 Limpeza do fluxo de palavras (EPUB)

Saem das palavras, em qualquer configuração:

- **Chamadas de nota:**
  - elementos com `epub:type="noteref"` ou `role="doc-noteref"`;
  - links `<a href="…#…">` cujo texto visível é só número ou símbolo de nota (`1`, `[12]`, `(3)`, `*`, `†`, `‡`, `§`), com ou sem `<sup>`.
  - O `<sup>` **sem link** fica, por exemplo `m²` e `4º`.
- **Legendas e créditos** das imagens de conteúdo (8.3). Vão só para a tela da imagem.
- **Números de página impressos:**
  - o texto de elementos `pagebreak`;
  - o número que o OCR deixou no fim de cada página escaneada (8.4).

Isso não muda o ritmo de nenhuma palavra que fica. A palavra `humana”.` volta a ter a pausa de fim de frase do Nano.

### 8.3 Imagens

**Onde aparecem no XHTML:**
- `<img src>`;
- `<image xlink:href>` ou `href` dentro de `<svg>`. Hoje o `<svg>` é pulado inteiro; ele continua pulado, mas a imagem dentro dele é registrada.

**Param a leitura** (decisão do Arthur) as imagens de conteúdo:
- imagem dentro de `<figure>`;
- imagem com legenda;
- imagem com o menor lado ≥ 200 px.

**São puladas em silêncio:**
- imagens pequenas sem figura nem legenda (vinhetas, separadores, capitulares);
- **imagens repetidas**: o mesmo arquivo usado em mais de um lugar do livro (ornamentos);
- **a capa**, identificada por qualquer destes:
  - `<meta name="cover">` no OPF;
  - item com `properties="cover-image"`;
  - `<guide>` com `type="cover"`;
  - primeiro documento do spine que só tem uma imagem;
- **fotos de página escaneada**, de duas formas (decisão minha):
  - nos livros escaneados (8.4), a imagem de cada documento-página;
  - em qualquer livro, se ≥ 80% dos documentos têm exatamente uma imagem e também texto. A regra conta só as tags, sem ler as imagens.

**Tamanho da imagem:**
- vem dos atributos `width` e `height` quando existem;
- senão, do cabeçalho do arquivo (PNG IHDR, JPEG SOF, GIF, BMP), lendo **só o começo** da entrada do zip, e não a imagem inteira. Isso exige uma leitura parcial no `zip.lua`: seek direto se a entrada estiver sem compressão, ou inflate com limite de saída;
- as fotos dos livros escaneados nem chegam a ser lidas.

**Legenda** (decisão do Arthur: `figcaption` ou o texto que acompanha a imagem):
- `figcaption` da mesma `figure`;
- senão, os blocos vizinhos à imagem, antes ou depois, no mesmo contêiner, cuja classe contém `caption`, `legenda`, `credit` ou `credito`;
- texto começando com `©` ou `(c)` é **crédito**: aparece menor, depois da legenda;
- o `alt` só vira legenda se não houver outra e se tiver conteúdo real (não vazio, não "Image", "Imagem", "Image 38" nem nome de arquivo). Decisão minha.

Se o formato não pode ser mostrado (GIF, WebP, SVG vetorial) ou a imagem falha ao abrir, a tela de imagem aparece mesmo assim, com o aviso "Não consigo mostrar esta imagem" e a legenda. Assim a legenda, que saiu do fluxo, não se perde. Decisão minha.

### 8.4 Páginas

Três fontes, na ordem de prioridade. O livro usa a primeira que encontrar.

1. **Páginas marcadas no EPUB** (`kind = "impressa"`):
   - `epub:type="pagebreak"` ou `role="doc-pagebreak"`; o rótulo vem de `title`, `aria-label` ou do texto, e o texto sai do fluxo;
   - `page-list` no `nav` ou `pageList` no NCX, cujos destinos são resolvidos pela âncora;
   - âncoras cujo `id` segue `page_N`, `pageN`, `pg_N`, `pN` (sem diferenciar maiúsculas), aceitas quando há pelo menos 10 no livro e os números crescem na ordem de leitura na maior parte do livro.
   - **A âncora aponta para a palavra exata**, não para o início do parágrafo. Na China, `page_89` está no meio de uma frase. Hoje as âncoras do sumário só têm precisão de bloco; para páginas, o `xhtml.blocks` precisa registrar em que palavra do bloco cada âncora cai.
2. **Livro escaneado, um arquivo por página** (`kind = "escaneada"`):
   - vale quando pelo menos 50% dos documentos do spine têm título "Page N", "Página N" ou só um número;
   - cada documento vira uma página com o rótulo N;
   - esses títulos **deixam de virar capítulos**; hoje viram, via `translatePage`;
   - se a última palavra do documento é um número inteiro e, na maioria das páginas, esse número segue a sequência das páginas com deslocamento constante (o caso da Divina Comédia), ele sai do fluxo.
3. **Página virtual** (`kind = "virtual"`; decisão minha):
   - a cada 300 palavras, cortada no fim da próxima frase (`endsSentence`); sem fim de frase nas 150 palavras seguintes, corta ali mesmo;
   - rótulo mostrado como "~p. 12", para não parecer a página impressa;
   - vale para EPUB sem marca, TXT e .rsvp;
   - é calculada ao abrir o livro e não precisa de cache.

**O momento da virada** (o Arthur pediu "como a pausa na pontuação"):
- quando a leitura **avança** da palavra `i` para `i + 1` e `i + 1` começa uma página (exceto a primeira página do livro), a sessão soma a **pausa da virada de página** à duração da palavra `i`;
- ajuste "Pausa na virada de página": Desligada, 50 a 1000 ms, passo de 50, padrão de 300 ms. O padrão e a faixa são decisão minha;
- **aviso:** o rodapé mostra o rótulo da página ("p. 89" ou "~p. 12") por 1,5 s depois da virada, mesmo com o progresso oculto. Com a pausa desligada, o aviso também some;
- saltos (frase, parágrafo, capítulo, visão de página) não pausam nem avisam.

### 8.5 Parada na imagem e tela de imagem

**Na leitura:**
- com "Mostrar imagens: Sim", quando a leitura avança de `i` para `i + 1` e há imagens com `at = i + 1`, a sessão pausa ao fim da duração da palavra `i`, grava o progresso e a leitura abre a **tela de imagem** com essas imagens em sequência;
- **A** passa para a próxima imagem da mesma posição. Depois da última, a leitura continua da palavra `i + 1`, já tocando;
- **B** pula as imagens que restam e continua a leitura da mesma forma, para ninguém ficar preso;
- uma imagem depois da última palavra aparece antes de "Fim do livro";
- saltos não abrem imagens;
- com "Mostrar imagens: Não", nada para. As legendas continuam fora do fluxo, para o progresso não mudar com o ajuste.

**Tela de imagem** (decisão do Arthur):
- imagem inteira, ajustada à área livre de 640×480 sem cortar, com a legenda embaixo e o crédito menor depois dela;
- legenda longa: até 5 linhas, depois fonte menor e, no limite, reticências;
- **direcional ou analógico esquerdo** movem a imagem quando há zoom; **L1/R1** diminuem e aumentam o zoom (ajustada, 2×, 3×, 4×), centrado no meio da vista;
- **rodapé:** os controles e "N de M", em que N é a posição da imagem entre todas as imagens que param no livro;
- a imagem é decodificada ao abrir a tela (zip → `FileData` → `ImageData` → `Image`) e liberada ao fechar;
- se for maior que o limite de textura da GPU (`love.graphics.getSystemLimits().texturesize`), aparece o aviso de 8.3.

**Na visão de página (X)** (decisão do Arthur: "último recurso"):
- um ícone de imagem, desenhado com formas e não com emoji (as fontes não têm o glifo), marca a posição da imagem no parágrafo;
- se o parágrafo mostrado tem imagem, aparece a dica "Y imagem", e o **Y** abre a tela de imagem. Ali, A e B voltam à visão de página. Decisão minha.

### 8.6 Ajustes

Duas linhas novas na tela de ajustes, gravadas na configuração global:

- **Mostrar imagens:** Sim / Não (padrão: Sim);
- **Pausa na virada de página:** Desligada, 50 a 1000 ms (padrão: 300 ms).

### 8.7 Cache e progresso

**Cache:**
- `CACHE_VERSION` passa a 2;
- o arquivo em cache ganha as seções de páginas marcadas ou escaneadas (`first`, `label`, `kind`) e de imagens (`at`, `path`, `caption`, `credit`);
- as páginas virtuais não vão para o cache.

**Correção do progresso de livros já começados:**
- o progresso passa a guardar a versão do processamento (`cacheVersion`);
- ao abrir um livro cujo progresso é de versão anterior:
  1. **antes** de sobrescrever o cache, lê do cache antigo (`LRSVP1 1`) umas 8 palavras a partir do índice salvo;
  2. procura essa sequência no livro novo, perto da posição proporcional (`index × novo / antigo`, usando o `count` salvo). Na comparação, ignora os dígitos de nota grudados no fim da palavra;
  3. sem cache antigo ou sem encontrar, usa a posição proporcional, recuada para o início da frase;
  4. grava o progresso já na versão nova.
- O percentual da biblioteca usa o mesmo índice e continua coerente.

### 8.8 Repositório

- `LICENSE`: MIT, "Copyright (c) 2026 Arthur", o nome que está no `git config`. O Arthur pode trocar.
- O aviso MIT do RSVP Nano ("Copyright (c) 2026 RSVP Nano contributors") é mantido em `THIRD_PARTY_NOTICES.md`, porque o motor de ritmo é um porte fiel do `ReadingLoop.cpp`, há fixtures de teste vindas do Nano e as fontes vieram do pacote dele. As fontes ficam com as licenças OFL que já acompanham `app/fonts/`. O construtor confere se cada pasta tem a sua.
- `README.md` em português:
  - o que é;
  - capturas de tela (hoje `shots/` está no `.gitignore`; as escolhidas vão para `docs/img/`);
  - como instalar (`instalar-no-cartao.sh`);
  - botões e formatos;
  - créditos: RSVP Nano, de Ionuț Decebal (https://github.com/ionutdecebal/rsvpnano), e as fontes;
  - licença.
- O design e o plano da versão 1, hoje fora do repositório (`../docs/`), são copiados para `docs/` do repositório, para o histórico ficar junto do código.
- Commits sem linha de atribuição a ferramentas (regra do Arthur).

## 9. Verificação

1. **Testes automáticos** (`luajit tests/run.lua`), com fixtures **geradas** que imitam cada caso real:
   - estilo calibre/China: `page_N` no meio da frase, notas `<a><sup>N</sup></a>`, `div.group` com imagem, `caption` e `©` crédito, ornamento repetido, imagem pequena e capa;
   - escaneado: documentos "Page N", uma foto por página e número no fim do texto;
   - EPUB 3 padrão: `pagebreak`, `page-list`, `figure`/`figcaption` e imagem dentro de `<svg>`;
   - TXT longo para páginas virtuais.
2. **Paridade:** `tests/test_parity.lua` passa sem nenhuma alteração.
3. **Sessão:**
   - a pausa da página entra só ao avançar e só na virada;
   - a parada na imagem acontece depois da duração da palavra anterior;
   - várias imagens na mesma posição aparecem em sequência;
   - saltos não disparam nada;
   - "Mostrar imagens: Não" não para.
4. **Cache e progresso:** ida e volta do formato v2; correção a partir de um cache v1 com legendas e notas, com e sem cache antigo.
5. **No PC, com os livros reais da Área de Trabalho** (só localmente):
   - China: notas somem, o caderno de fotos para foto a foto, a legenda do imperador aparece na tela da imagem, páginas p. 1–624;
   - Guerra dos Tronos e Divina Comédia: nenhuma parada, páginas escaneadas, sem os 582 capítulos "Página N", números de página da Divina somem;
   - Tolkien: os mapas param;
   - Musashi e Camus: páginas virtuais.
6. **No console:**
   - uma imagem de cerca de 700×1000 aparece em menos de 1 s;
   - zoom e movimento fluidos;
   - o tempo de abrir a Guerra dos Tronos pela primeira vez não piora de forma perceptível;
   - o progresso da China volta no lugar certo.

## 10. Depois da rodada (decidir com o Arthur)

- Juntar `feat/leitor-rsvp` e `feat/imagens-e-paginas` na `main`.
- Criar o repositório no GitHub e enviar. É uma ação pública e precisa do OK dele na hora.

## 11. Fica a critério de quem constrói

- Limiares exatos das heurísticas: os números acima são o ponto de partida, e os livros reais são a referência.
- Formato exato das novas seções do cache e divisão em módulos (por exemplo, `ui/image_screen.lua`).
- Medidas, cores e posição do aviso de página e da tela de imagem, seguindo o tema ativo.
- Passos de zoom, velocidade do movimento, zona morta do analógico e repetição do direcional na tela de imagem.
- Desenho do ícone de imagem na visão de página.
- Comportamento com uma imagem antes da primeira palavra: aparece ao dar play no começo do livro.
- Manter ou não os números das notas dentro da própria seção de notas (links de volta, `doc-backlink`). Os números de página com link num índice remissivo também saem; no RSVP eles não têm uso.
- Ordem quando uma virada de página e uma imagem caem na mesma posição: a imagem primeiro, depois a pausa da página.
- Ícone de imagem na visão de página com "Mostrar imagens: Não": pode continuar aparecendo, porque é o caminho para ver a imagem.

## 12. Decisões minhas para o Arthur conferir

1. Padrão da pausa de página: 300 ms; faixa de 50 a 1000 ms; o aviso some junto com a pausa.
2. Página virtual de 300 palavras, cortada no fim da frase, com o rótulo "~p. N".
3. Imagem que não pode ser mostrada: a tela aparece com o aviso e a legenda.
4. Na visão de página, Y abre a imagem do parágrafo.
5. Correção do progresso: pelas palavras do cache antigo e, sem ele, pela posição proporcional.
6. Titular da licença: "Arthur".
7. Os documentos da versão 1 são copiados para `docs/` do repositório.
