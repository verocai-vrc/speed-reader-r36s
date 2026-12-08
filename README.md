# Leitor RSVP para o R36S

Leitor de livros de **uma palavra por vez** (RSVP, *Rapid Serial Visual Presentation*) para o console
portátil **R36S** com ArkOS. A palavra aparece sempre no mesmo lugar da tela, com a letra de foco
destacada, num ritmo que você controla pelos botões do console.

É um porte em [LÖVE](https://love2d.org/) do [RSVP Nano](https://github.com/ionutdecebal/rsvpnano), de
Ionuț Decebal. As regras de ritmo são as mesmas do Nano, e um teste confere isso palavra por palavra.

| Biblioteca | Detalhes do livro |
|---|---|
| ![Biblioteca](docs/img/biblioteca.png) | ![Detalhes do livro](docs/img/detalhes.png) |

| Leitura (pausada) | Visão de página |
|---|---|
| ![Leitura](docs/img/leitura.png) | ![Visão de página](docs/img/pagina.png) |

| Navegar | Estatísticas |
|---|---|
| ![Navegar](docs/img/navegar.png) | ![Estatísticas](docs/img/estatisticas.png) |

| Ajustes | Mapa dos botões |
|---|---|
| ![Ajustes](docs/img/ajustes.png) | ![Mapa dos botões](docs/img/botoes.png) |

| Consulta (Português) | Consulta (English) |
|---|---|
| ![Consulta em português](docs/img/consulta.png) | ![Consulta em inglês](docs/img/consulta-en.png) |

| Pausada, carregando | Cursor na visão de página |
|---|---|
| ![Leitura pausada com a bateria carregando](docs/img/bateria.png) | ![Cursor](docs/img/cursor.png) |

| Data e hora | Diagnóstico |
|---|---|
| ![Data e hora](docs/img/relogio.png) | ![Diagnóstico](docs/img/diagnostico.png) |

As capturas usam livros de demonstração: os títulos são de clássicos em domínio público ou inventados, mas o
texto e as capas foram gerados só para as imagens.

## O que ele faz

- Lê **EPUB** (2 e 3, sem DRM), **TXT** (UTF-8 ou Latin-1) e **.rsvp** (formato do Nano). Na instalação,
  converte **MOBI, AZW3, AZW, FB2, DOCX e ODT** para EPUB, se o Calibre estiver no PC.
- Usa o mesmo ritmo do Nano: pausas na pontuação, palavras longas e complexas ficam mais tempo na tela,
  e o passo de velocidade (ppm) é o mesmo. A prévia nos ajustes mostra o efeito de cada pausa na hora.
- **Biblioteca** com as seções Lendo, Novos e Terminados, a capa de cada EPUB, o autor, o tempo que falta e a
  página em que você está ("42% · p. 89/624"). X mostra os detalhes do livro (palavras, capítulos, páginas) e
  deixa recomeçar ou marcar como lido.
- **Dicionário** (R3, como no Kindle): com a leitura pausada, R3 mostra a palavra num dicionário de português e
  num de inglês, com a pronúncia e as acepções; a lista das palavras consultadas fica na aba Palavras do
  Navegar e num arquivo de texto. Na visão de página, o analógico direito move um cursor para escolher a
  palavra, e A recomeça a leitura dali.
- **Notas de rodapé:** um ponto ao lado da palavra avisa que ela tem nota; R3 mostra a nota (na aba Nota do
  painel Consultar) sem perder o lugar.
- **Itálico** do livro aparece na palavra, e palavras longas demais para a tela são divididas ou diminuídas.
- **Navegar** (Y): capítulos com o tempo de cada um, marcas, galeria de imagens e "Ir para" uma página do
  livro impresso ou uma porcentagem.
- **Marcas:** Select marca a frase. As marcas ficam na aba Marcas e num arquivo de texto em
  `ports/leitor-rsvp/dados/marcas/`, para copiar no PC.
- Para nas **imagens** e nas **tabelas** do livro (fotos, mapas, ilustrações, tabelas com zoom e rolagem).
- Mostra a **página** do livro impresso quando o EPUB a marca; segurar X espia a página e soltar volta à
  leitura. Em livros sem marcas, usa páginas aproximadas de cerca de 300 palavras.
- **Ao retomar**, mostra o fim do trecho anterior; um **cartão de capítulo** mostra o capítulo e quanto
  tempo ele leva. L3 repete a última frase devagar.
- **Hábito de leitura:** estatísticas do dia, da semana e da sequência de dias; resumo de cada sessão ao
  voltar à biblioteca; timer que pausa no fim do parágrafo depois de 5 a 60 minutos.
- **Tela:** 14 temas, tema noturno automático por horário, brilho com Select + cima ou baixo e várias fontes
  legíveis, incluindo Atkinson Hyperlegible e OpenDyslexic. A barra de progresso mostra o livro inteiro ou o
  capítulo atual.
- **Bateria:** com a leitura pausada, a porcentagem ao lado do ícone e, depois de medir o consumo, quanto tempo
  de leitura ela ainda dá ("62% · ~5 h"); um raio no ícone quando está carregando; avisos em 10% e 5%.
- **Energia:** largado (sem botão e sem leitura rolando), o leitor escurece a tela e põe o console para dormir;
  ao acordar, a leitura está pausada e mostra o trecho anterior. Veja [Energia e sistema](#energia-e-sistema).
- **Ligar direto no leitor**, **data, hora e fuso** e uma tela de **diagnóstico**, em Ajustes → Sistema.
- Grava o progresso de cada livro, inclusive se o console for desligado no botão.

## Instalação

Com o cartão do console num leitor de cartão do PC:

```bash
bash instalar-no-cartao.sh --livros ~/Livros
```

O script copia o app para a partição EASYROMS (`ports/leitor-rsvp/`, o atalho `ports/Leitor RSVP.sh` e os
livros em `books/`). Ele não mexe na partição do sistema. Arquivos MOBI, AZW3, AZW, FB2, DOCX e ODT viram
EPUB com o `ebook-convert` do [Calibre](https://calibre-ebook.com/); sem o Calibre, eles são pulados com um
aviso.

Na primeira vez que você abrir **Ports → Leitor RSVP** no console, o app registra o sistema **Livros** no
EmulationStation. Depois de reiniciar o EmulationStation, cada livro aparece como um item, com favoritos e
busca. Ao sair do leitor, ele grava em `books/gamelist.xml` a capa, o autor e o progresso de cada livro
(a primeira versão do arquivo fica em `gamelist.xml.antes-leitor-rsvp`); as capas novas aparecem depois de
reiniciar o EmulationStation. Isso pode ser desligado em **Ajustes → Sistema**.

## Dicionário

Os dicionários vêm do [reader.dict](https://www.reader-dict.com), feito a partir do Wikcionário (licença
CC BY-SA 4.0). Eles não estão no repositório: baixe e converta no PC uma vez (precisa do Python 3):

```bash
mkdir -p ../dicionarios-fonte && cd ../dicionarios-fonte
curl -LO https://www.reader-dict.com/file/pt/dict-pt-pt-noetym.df.bz2
curl -LO https://www.reader-dict.com/file/en/dict-en-en-noetym.df.bz2
cd -
python3 tools/dicionario.py ../dicionarios-fonte/dict-pt-pt-noetym.df.bz2 pt .dicionarios
python3 tools/dicionario.py ../dicionarios-fonte/dict-en-en-noetym.df.bz2 en .dicionarios
```

A conversão leva menos de um minuto e gera cerca de 130 MB em `.dicionarios/`. O instalador copia essa pasta
para `ports/leitor-rsvp/dicionarios/` (ou outra, com `--dicionarios DIR`); instalar de novo sem ela não apaga
os dicionários que já estão no cartão.

Na consulta, L1/R1 trocam entre Português, English e Nota; ←/→ passam pelos verbetes quando há mais de um
("foi" → ser e ir); ↑/↓ rolam. O idioma escolhido fica gravado para o livro (o primeiro vem do texto). As
palavras consultadas ficam na aba **Palavras** do Navegar (A consulta de novo, X apaga) e em
`ports/leitor-rsvp/dados/palavras/<título>.txt`, uma por linha com a primeira acepção e a página.

## Energia e sistema

Tudo em **Ajustes → Sistema**:

- **Dormir quando largado:** igual ao sistema (o tempo do ArkOS, 5 min no cartão de fábrica), 5, 10, 15 ou 30 min,
  ou nunca. Enquanto o leitor está aberto, a suspensão automática do ArkOS fica parada (ela dormiria o console no
  meio de um livro, porque a leitura não usa botões) e volta quando o leitor fecha. O leitor conta o tempo só
  com a leitura parada; 30 s antes, escurece a tela, e qualquer botão acende de novo. Carregando, só escurece.
- **Desligar se dormir mais de** 6, 12 ou 24 h (só aparece se o console tem relógio com despertador, o RTC):
  com o leitor aberto, o despertador fica programado; se o console dormir esse tempo todo, ele acorda, grava e
  desliga, para não gastar a bateria até o fim. O Diagnóstico tem um teste do despertador.
- **Ao ligar o console:** EmulationStation, o último livro ou a biblioteca. As opções do leitor põem um gancho
  marcado (`# leitor-rsvp: início` … `fim`) em `/usr/bin/emulationstation/emulationstation.sh`, no ramo normal do
  boot; a primeira versão do arquivo fica em `emulationstation.sh.antes-leitor-rsvp`. Sair do leitor (B na
  biblioteca ou Select + Start) abre o EmulationStation como sempre, e segurar A no boot continua abrindo o menu
  de recuperação. Voltar para "EmulationStation" tira o gancho. Se uma atualização do ArkOS apagar o gancho, o
  leitor o põe de novo ao abrir e avisa.
- **Data e hora:** dia, mês, ano, hora, minuto e fuso (Brasília, Noronha, Manaus, Rio Branco, Lisboa, Nova
  York, Londres ou UTC). Sem internet o console nunca acerta o relógio, e o cartão de fábrica vem em UTC (3 h à
  frente de Brasília); se o ano parecer errado, o leitor avisa ao abrir. O EmulationStation passa a usar um fuso
  novo depois de reiniciar.
- **Diagnóstico:** bateria, hora local e UTC, fuso, RTC, suspensão, gancho do boot e dicionários. O mesmo texto
  vai para `ports/leitor-rsvp/dados/log.txt` cada vez que o leitor abre.

### Investigar reinícios

O ArkOS não guarda o log do sistema entre um boot e outro, então o próprio leitor registra o que precisa em
`ports/leitor-rsvp/dados/`:

- **`energia.txt`:** uma linha por minuto e uma a cada evento (`início`, `dormir`, `acordou`, `desligar`,
  `saída`, `erro`), com bateria (`bat`, tensão `v`, corrente `ma`, `st`), memória livre do sistema (`livre`),
  memória do Lua (`lua`), temperatura e se estava lendo. Cada linha vai para o cartão na hora: se o console apagar
  de repente, a última linha antes do `início` seguinte mostra como estavam a bateria e a memória. Passando de
  512 KB, vira `energia.txt.1`.
- **`log.txt`** e **`diag/log-1.txt` … `log-5.txt`:** a saída do leitor desta vez e das cinco anteriores (antes,
  cada abertura apagava a anterior). No fim, o `abrir.sh` anota o status de saída do LÖVE: 0 é normal, 137 é
  processo morto (por exemplo, memória acabando) e 139 é falha de segmentação. Saída anormal leva junto o fim do
  `dmesg`.
- **`diag/boot-<data>-<id>/`:** uma pasta por boot (as 10 mais recentes) com o `dmesg.txt` do boot e, se o kernel
  anterior caiu sem cortar a energia, o `pstore/` com o log dele.

Como ler: um `início` logo depois de uma linha `minuto` com `lendo=1`, sem `saída`, `dormir` ou `desligar` entre
as duas, é queda (energia ou travamento). Se a `v` vinha caindo ou a `livre` encolhendo, aí está a pista.

## Botões

Segure **Select** durante a leitura para ver o mapa dos botões na tela.

| Botão | Na leitura |
|---|---|
| A | ler e pausar (ou ler só enquanto está apertado, no ajuste "Segurar para ler") |
| ↑ / ↓ | mais e menos palavras por minuto |
| ← / → | frase anterior e seguinte |
| L1 / R1 | parágrafo anterior e seguinte |
| L2 / R2 | capítulo anterior e seguinte |
| X | visão de página; segurar X espia a página e soltar volta |
| Y | navegar: capítulos, marcas, imagens e "Ir para" |
| Select | marcar a frase (de novo, desmarca) |
| R3 (apertar o analógico direito) | consultar a palavra no dicionário (e a nota, se houver) |
| analógico direito ← / → | com a leitura pausada, palavra anterior e seguinte |
| L3 (apertar o analógico esquerdo) | repetir a última frase devagar |
| Select + ↑ / ↓ | brilho da tela |
| Start | ajustes |
| B | voltar (grava o progresso) |
| Select + Start | sair para o EmulationStation |

| Botão | Na visão de página (X) |
|---|---|
| analógico direito | mover o cursor: ← / → uma palavra, ↑ / ↓ uma linha |
| A | ler a partir do cursor |
| R3 | consultar a palavra do cursor (as notas do parágrafo ficam na aba Nota) |
| ← / → | parágrafo anterior e seguinte |
| ↑ / ↓, L1 / R1 | rolar |
| Y | imagens do parágrafo |
| B | voltar à leitura |

| Botão | Na biblioteca |
|---|---|
| A | abrir o livro |
| ↑ / ↓ | escolher; ← / → pulam uma tela |
| X | detalhes do livro |
| Y | estatísticas |
| Start | ajustes |
| B | sair |

| Botão | Na tela de imagem ou tabela |
|---|---|
| A | próxima imagem, ou continuar a leitura depois da última |
| B | voltar à leitura |
| L1 / R1 | menos e mais zoom (na tabela, tamanho da letra) |
| direcional ou analógicos | mover a imagem com zoom ou rolar a tabela |

## Desenvolvimento

Tudo roda no PC com o LÖVE e o LuaJIT locais (em `.ferramentas/`, fora do git):

```bash
source tools/env.sh
luajit tests/run.lua
```

- `bash tests/test_launch.sh`, `bash tests/test_instalar.sh` e `bash tests/test_dicionario.sh` testam o
  lançador, o instalador e a conversão dos dicionários.
- `tools/screenshot.sh <nome> "<ações>" [livro]` abre o app num X virtual e grava uma captura em `shots/`.
  `LEITOR_BATERIA`, `LEITOR_RTC`, `LEITOR_LOCALTIME` e `LEITOR_DICIONARIOS` trocam a bateria, o RTC, o fuso e os
  dicionários por pastas falsas. Fora do console, o leitor não suspende, não mexe no RTC nem na hora.
- `parity/` gera o gabarito de ritmo a partir do código C++ do Nano.
- Os documentos de design e os planos ficam em `docs/`.

## Créditos

- **RSVP Nano**, de Ionuț Decebal e colaboradores (licença MIT): https://github.com/ionutdecebal/rsvpnano
- Fontes sob a SIL Open Font License: Andika, Atkinson Hyperlegible, Courier Prime, Literata, Noto Serif JP e
  OpenDyslexic.
- Dicionários: **reader.dict** (https://www.reader-dict.com), a partir do Wikcionário, sob a licença
  CC BY-SA 4.0; não ficam no repositório.

Detalhes em [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).

## Licença

MIT. Veja [`LICENSE`](LICENSE).
