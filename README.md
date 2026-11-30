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

As capturas usam livros de demonstração: os títulos são de clássicos em domínio público, mas o texto e as
capas foram gerados só para as imagens.

## O que ele faz

- Lê **EPUB** (2 e 3, sem DRM), **TXT** (UTF-8 ou Latin-1) e **.rsvp** (formato do Nano). Na instalação,
  converte **MOBI, AZW3, AZW, FB2, DOCX e ODT** para EPUB, se o Calibre estiver no PC.
- Usa o mesmo ritmo do Nano: pausas na pontuação, palavras longas e complexas ficam mais tempo na tela,
  e o passo de velocidade (ppm) é o mesmo. A prévia nos ajustes mostra o efeito de cada pausa na hora.
- **Biblioteca** com as seções Lendo, Novos e Terminados, a capa de cada EPUB, o autor e o tempo que falta.
  X mostra os detalhes do livro (palavras, capítulos, páginas) e deixa recomeçar ou marcar como lido.
- **Dicionário** (R3, como no Kindle): com a leitura pausada, R3 mostra a palavra num dicionário de português e
  num de inglês, com a pronúncia e as acepções; a lista das palavras consultadas fica na aba Palavras do
  Navegar e num arquivo de texto. Na visão de página, o analógico direito escolhe a palavra.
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
- **Tela:** 14 temas, tema noturno automático por horário, brilho com Select + cima ou baixo, aviso de
  bateria fraca e várias fontes legíveis, incluindo Atkinson Hyperlegible e OpenDyslexic.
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
