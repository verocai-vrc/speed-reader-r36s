# Leitor RSVP para o R36S

Leitor de livros de **uma palavra por vez** (RSVP, *Rapid Serial Visual Presentation*) para o console
portátil **R36S** com ArkOS. A palavra aparece sempre no mesmo lugar da tela, com a letra de foco
destacada, num ritmo que você controla pelos botões do console.

É um porte em [LÖVE](https://love2d.org/) do [RSVP Nano](https://github.com/ionutdecebal/rsvpnano), de
Ionuț Decebal. As regras de ritmo são as mesmas do Nano, e um teste confere isso palavra por palavra.

| Biblioteca | Leitura (pausada) |
|---|---|
| ![Biblioteca](docs/img/biblioteca.png) | ![Leitura](docs/img/leitura.png) |

| Visão de página | Ajustes |
|---|---|
| ![Visão de página](docs/img/pagina.png) | ![Ajustes](docs/img/ajustes.png) |

## O que ele faz

- Lê **EPUB** (2 e 3, sem DRM), **TXT** (UTF-8 ou Latin-1) e **.rsvp** (formato do Nano).
- Usa o mesmo ritmo do Nano: pausas na pontuação, palavras longas e complexas ficam mais tempo na tela,
  e o passo de velocidade (ppm) é o mesmo.
- Para nas **imagens** do livro (fotos, mapas, ilustrações) e as mostra com legenda, zoom e movimento.
- Mostra a **página** do livro impresso quando o EPUB a marca, e faz uma pausa curta ao virar a página. Em
  livros sem marcas, usa páginas aproximadas de cerca de 300 palavras.
- Tira do texto as chamadas de nota e os números de página que atrapalham a leitura.
- Grava o progresso de cada livro, inclusive se o console for desligado no botão.
- Tem 14 temas e várias fontes legíveis, incluindo Atkinson Hyperlegible e OpenDyslexic.

## Instalação

Com o cartão do console num leitor de cartão do PC:

```bash
bash instalar-no-cartao.sh --livros ~/Livros
```

O script copia o app para a partição EASYROMS (`ports/leitor-rsvp/`, o atalho `ports/Leitor RSVP.sh` e os
livros em `books/`). Ele não mexe na partição do sistema. Na primeira vez que você abrir **Ports → Leitor
RSVP** no console, o app registra o sistema **Livros** no EmulationStation. Depois de reiniciar o
EmulationStation, cada livro aparece como um item, com favoritos e busca.

## Botões

| Botão | Na leitura |
|---|---|
| A | ler e pausar |
| ↑ / ↓ | mais e menos palavras por minuto |
| ← / → | frase anterior e seguinte |
| L1 / R1 | parágrafo anterior e seguinte |
| L2 / R2 | capítulo anterior e seguinte |
| X | visão de página (o parágrafo atual; Y abre a imagem dele, se houver) |
| Y | lista de capítulos |
| Start | ajustes |
| B | voltar (grava o progresso) |
| Select + Start | sair para o EmulationStation |

| Botão | Na tela de imagem |
|---|---|
| A | próxima imagem, ou continuar a leitura depois da última |
| B | voltar à leitura |
| L1 / R1 | menos e mais zoom |
| direcional ou analógico | mover a imagem com zoom |

## Desenvolvimento

Tudo roda no PC com o LÖVE e o LuaJIT locais (em `.ferramentas/`, fora do git):

```bash
source tools/env.sh
luajit tests/run.lua
```

- `tools/screenshot.sh <nome> "<ações>" [livro]` abre o app num X virtual e grava uma captura em `shots/`.
- `parity/` gera o gabarito de ritmo a partir do código C++ do Nano.
- Os documentos de design e os planos ficam em `docs/`.

## Créditos

- **RSVP Nano**, de Ionuț Decebal e colaboradores (licença MIT): https://github.com/ionutdecebal/rsvpnano
- Fontes sob a SIL Open Font License: Andika, Atkinson Hyperlegible, Courier Prime, Literata, Noto Serif JP e
  OpenDyslexic.

Detalhes em [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).

## Licença

MIT. Veja [`LICENSE`](LICENSE).
