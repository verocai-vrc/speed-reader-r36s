# Avisos de terceiros

O Leitor RSVP é um projeto próprio, publicado sob a licença MIT (veja `LICENSE`). Ele inclui ou deriva
de trabalhos de terceiros, listados abaixo com as respectivas licenças.

## RSVP Nano

- Projeto: https://github.com/ionutdecebal/rsvpnano (Ionuț Decebal e colaboradores)
- O que vem dele:
  - o motor de ritmo (`app/lib/pacing.lua`) é um porte fiel, em Lua, das regras do `ReadingLoop.cpp`
    (duração por palavra, pausas de pontuação, palavras longas e complexas, abreviações, letra de foco e
    passo de WPM);
  - a leitura dos formatos `.rsvp`, EPUB e TXT segue o comportamento do `IndexedBook` e do conversor do Nano;
  - os arquivos de teste em `tests/fixtures/nano/` e o gabarito de `parity/expected.tsv`, gerado compilando o
    `ReadingLoop.cpp` do Nano (o código C++ dele não é incluído aqui);
  - as fontes em `app/fonts/` vieram do pacote do Nano (cada uma com a sua licença, abaixo).

Licença original do RSVP Nano:

```
MIT License

Copyright (c) 2026 RSVP Nano contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Fontes

Todas sob a SIL Open Font License 1.1. O texto de cada licença está ao lado da fonte:

| Fonte | Licença |
|---|---|
| Andika | `app/fonts/andika/OFL.txt` |
| Atkinson Hyperlegible | `app/fonts/atkinson-hyperlegible/OFL.txt` |
| Courier Prime | `app/fonts/courier-prime/OFL.txt` |
| Literata | `app/fonts/literata/OFL.txt` |
| Noto Serif JP | `app/fonts/noto-serif-japanese/OFL.txt` |
| OpenDyslexic | `app/fonts/opendyslexic/OFL.txt` |

## Dicionários (reader.dict / Wikcionário)

- Projeto: reader.dict, https://www.reader-dict.com (dicionários para leitores de e-book feitos a partir do
  Wikcionário / Wiktionary).
- Arquivos usados: `dict-pt-pt-noetym.df.bz2` e `dict-en-en-noetym.df.bz2` (versões sem etimologia).
- Licença dos dados: Creative Commons Atribuição-CompartilhaIgual 4.0 Internacional (CC BY-SA 4.0),
  https://creativecommons.org/licenses/by-sa/4.0/ — o texto dos verbetes é dos colaboradores do Wikcionário.
- O que o leitor faz com eles: `tools/dicionario.py` converte os arquivos para texto simples com índice
  (`.dat`, `.idx`, `.fold`). Os arquivos gerados são uma adaptação sob a mesma licença CC BY-SA 4.0. Eles **não
  estão neste repositório**: cada pessoa baixa e converte no próprio PC, e o instalador os copia para o
  cartão junto com `dicionarios/LEIAME.txt`, que repete este aviso.
- O código do leitor (MIT) não deriva dos dicionários; só os lê.
