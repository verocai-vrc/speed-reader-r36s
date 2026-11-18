# Leitor RSVP para o R36S: design

Data: 2026-11-13. Status: aguardando aprovação do Arthur.

## 1. Intenção

O Arthur tem um leitor de leitura rápida próprio, o **RSVP Nano** (`~/Documents/esp32 rsvp nano/rsvpnano`, licença MIT, firmware de ESP32). O RSVP (Rapid Serial Visual Presentation) mostra o texto uma palavra por vez, num ritmo que o leitor controla.

Ele quer levar essa experiência para o **R36S**, para que o console vire uma central multimídia básica. Hoje o console já tem jogos, filmes (sistema Movies), música (Gmu Music Player) e vídeo online (wiliwili). Faltam os livros. O leitor tem que ser usado como um jogo: escolher o livro no menu, ajustar a velocidade, dar play e pausar.

O motor de ritmo do RSVP Nano não precisa ser o mesmo código, mas a experiência sim. As mesmas pausas e a mesma letra de foco são o que faz a leitura render.

## 2. Objetivos

1. Ler **EPUB, TXT e .rsvp** direto no console, com RSVP de uma palavra.
2. Ritmo **idêntico ao RSVP Nano**: mesmas regras de duração por palavra (pausas de pontuação, palavras longas e complexas), mesmo passo de WPM e mesma letra de foco. A paridade é verificada contra o código C++ original compilado no PC.
3. Integração em **dois lugares** (caminho C, escolhido pelo Arthur):
   - um sistema **"Livros"** no menu do EmulationStation (ES), em que cada livro é um item, com favoritos, recentes e busca do próprio ES;
   - um atalho **"Leitor RSVP"** em Ports, que abre a biblioteca do app (com o percentual lido de cada livro) e permite continuar o último livro. Esse atalho também é o que registra o sistema "Livros" (seção 7.4).
4. **Progresso salvo por livro**, que sobrevive a sair do app e a desligar o console sem sair.
5. **Portável**: tudo que é do app fica na partição de jogos (EASYROMS). A única alteração fora dela é uma entrada acrescentada ao `es_systems.cfg`, que é refeita automaticamente. A instalação vai funcionar de novo quando o Arthur trocar o firmware (dArkOSRE ou ArkOS4Clone) num cartão novo.
6. Interface em **português**.

## 3. Fora do escopo (não objetivos)

- Blocos de várias palavras (modo "chunks" do New UI do Nano), dicionário, frases fantasma.
- PDF direto no console. O caminho para PDF é converter para .rsvp no companion web do RSVP Nano.
- Sincronização por Wi-Fi, loja, contas.
- Escrita da direita para a esquerda e CJK. O LÖVE não faz shaping de árabe ou hebraico; o foco é latim com acentos.
- Áudio e TTS.
- Editar livros ou anotar.

## 4. Antiobjetivos (fracasso mesmo que "funcione")

- Qualquer risco ao boot ou ao sistema: **não mexer na partição BOOT**, no kernel nem no DTB.
- Quebrar ou esconder sistemas existentes do ES. A edição do `es_systems.cfg` tem que ser só um acréscimo, com cópia de segurança, e ser reversível.
- Gravar no cartão antes de existir o backup integral. O backup é feito por `scripts/backup-cartao.sh`; ver a seção 9.
- Ritmo "parecido" com o do Nano, mas diferente. Se a leitura não render como no Nano, falhou.
- Travar o console sem saída: Select+Start sempre tem que voltar ao ES.
- Gastar bateria à toa: nada de `perfmax` para o leitor.

## 5. Restrições (o que existe no console)

Levantado no cartão de fábrica (ArkOS 2.0 05312025, Ubuntu 19.10, aarch64):

- **Tela:** 640×480. **SoC:** RK3326 (4× Cortex-A35). Sem rede (o R36S não tem Wi-Fi).
- **LÖVE 11.4** em `/opt/love2d/love`, com as bibliotecas em `/opt/love2d/lib` (liblove, LuaJIT, PhysFS). Junto vêm `gptokeyb` e `gamecontrollerdb.txt`. Não há pygame.
- **Controle:** "GO-Super Gamepad", GUID `190000004b4800000011000000010000`. O `gamecontrollerdb.txt` do LÖVE já tem o mapeamento: a=b1, b=b0, x=b2, y=b3, back=b12 (Select), start=b13, D-pad b8–b11, L1=b4, R1=b5, L2=b6, R2=b7, L3=b14, R3=b15, analógicos a0–a3. A API de gamepad do LÖVE funciona com `SDL_GAMECONTROLLERCONFIG_FILE` apontando para esse arquivo, como faz o `/usr/local/bin/love.sh`.
- **Partições:** `/roms` é a EASYROMS (exFAT: sem symlinks e sem bit de execução confiável; scripts são chamados via `bash`). No modo de dois cartões existe `/roms2`; o `love.sh` deriva a raiz do caminho do arquivo, e o app deve fazer o mesmo.
- **ES:**
  - A lista de sistemas fica em `/etc/emulationstation/es_systems.cfg`, na partição root (ext4, de propriedade do root).
  - O usuário `ark` usa `sudo` sem senha (os comandos do próprio ES rodam `sudo perfmax`).
  - Ports é `/roms/ports/*.sh`, lançado via `/usr/local/bin/AltSDL.sh`.
  - O ES esconde sistemas sem nenhum arquivo.
- **Tema ativo:** `R36S-theme-epicnoir`, em `/roms/themes/`. Cada sistema tem uma pasta `<sistema>/theme.xml` que inclui `../theme.xml` e define textos (veja `videos/theme.xml`). A arte fica em `_art/posters/<sistema>.jpg` e `_art/controllers/<sistema>.png`.
- **Fontes:** as TTF do RSVP Nano (licença OFL, em `third_party/`) podem ser empacotadas: Atkinson Hyperlegible, Literata, OpenDyslexic, Andika e Courier Prime.
- **Texto:** TXT em português aparece em UTF-8 (com ou sem BOM) e em Latin-1/CP1252.

## 6. Abordagens consideradas

### 6.1 Onde o leitor aparece (decisão do Arthur: C)

| | Como é | Ganha | Custa |
|---|---|---|---|
| A | Sistema "Livros" no ES, um item por livro | Favoritos, recentes e busca do ES | Edita o `es_systems.cfg`; uma atualização pode desfazer |
| B | Um app só em Ports, com biblioteca própria | Não mexe no sistema; sobrevive a tudo | Sem favoritos e recentes do ES |
| **C** | **As duas coisas, com o mesmo leitor** | O melhor de A, e o atalho de B como garantia | Pouco trabalho a mais (entrada no ES e tema) |

Escolhido: **C**. Se uma atualização apagar o sistema "Livros", o atalho em Ports continua funcionando e o registra de novo.

### 6.2 Tecnologia (decisão minha)

| | Prós | Contras |
|---|---|---|
| **LÖVE 11.4 (Lua/LuaJIT)** | Já está no console; fontes TTF, gamepad e leitura de zip prontos; iteração rápida; roda igual no PC | Exige portar o motor de C++ para Lua |
| C++ nativo com SDL2 | Reaproveita o código do Nano quase literalmente | Exige toolchain aarch64 e sysroot do Ubuntu 19.10; iteração lenta; binário por firmware |
| Python 3.7 | Está no console | Sem pygame; SDL via ctypes seria frágil |

Escolhido: **LÖVE**. A paridade com o C++ é garantida por teste (seção 8), não por reaproveitar o código.

## 7. O que está decidido

### 7.1 Arquivos na EASYROMS

```
ports/Leitor RSVP.sh              # atalho em Ports (sem argumento: biblioteca)
ports/leitor-rsvp/                # o app (pasta rodada pelo LÖVE, sem empacotar)
  main.lua, conf.lua, ...         # código
  abrir.sh                        # lançador comum (Ports e sistema Livros)
  fontes/ (+ licenças OFL)
  tema-es/books/theme.xml, arte   # arquivos do tema para o sistema Livros
  dados/                          # estado: configurações, progresso, cache
books/                            # livros do usuário (EPUB, TXT, .rsvp)
  Bem-vindo ao Leitor RSVP.txt    # livro de exemplo e guia dos botões, texto original em PT
themes/<tema ativo>/books/        # copiado de tema-es/ no registro
themes/<tema ativo>/_art/posters/books.jpg (+ controllers/books.png)
```

O estado fica em `ports/leitor-rsvp/dados/`, e não ao lado dos livros, para não aparecer como pasta no sistema Livros do ES. Copiar `ports/leitor-rsvp/` para um cartão novo leva junto o progresso.

### 7.2 Lançador (`abrir.sh`)

- Descobre a raiz (`/roms` ou `/roms2`) pelo próprio caminho.
- Acha o LÖVE: tenta `/opt/love2d/love` e depois `command -v love`. Se não achar, mostra a mensagem no tty1 e sai.
- Exporta `LD_LIBRARY_PATH=/opt/love2d/lib` e `SDL_GAMECONTROLLERCONFIG_FILE=/opt/love2d/gamecontrollerdb.txt`.
- Inicia o `gptokeyb` só para a saída de emergência (Select+Start encerra o `love`), **sem mapear botões para teclas**, para não haver eventos duplicados. Encerra o `gptokeyb` ao sair.
- Roda `love <pasta-do-app> [caminho-do-livro]`.
- Sem `perfmax`.

### 7.3 Entrada no ES (sistema "Livros")

```xml
<system>
  <name>books</name>
  <fullname>Livros</fullname>
  <path>/roms/books/</path>
  <extension>.epub .EPUB .txt .TXT .rsvp .RSVP</extension>
  <command>/roms/ports/leitor-rsvp/abrir.sh %ROM%</command>
  <platform>books</platform>
  <theme>books</theme>
</system>
```

Os caminhos absolutos são gravados de acordo com a raiz real no momento do registro.

### 7.4 Registro automático (idempotente)

Na abertura do app pelo atalho em Ports:

1. Se o `es_systems.cfg` não tem `<name>books</name>`:
   1. copia o arquivo para `es_systems.cfg.antes-leitor-rsvp` (uma vez só);
   2. insere o bloco antes de `</systemList>` com `sudo`;
   3. valida que o XML continua bem formado (no mínimo: um único `</systemList>` e o bloco inteiro presente). Se falhar, restaura a cópia.
2. Copia o tema (`tema-es/`) para a pasta do tema ativo, lido de `ThemeSet` em `~/.emulationstation/es_settings.cfg`, se ainda não existir.
3. Garante que `/roms/books/` exista, com o livro de exemplo.
4. Se algo mudou, avisa na tela: "Livros instalado. Reinicie o EmulationStation (Start → Sair → Reiniciar)."

O app também oferece, nos ajustes, a opção **"Remover sistema Livros"**, que restaura o bloco original.

### 7.5 Formatos

O resultado de cada formato é o mesmo modelo de livro: uma lista de palavras, os inícios de parágrafo, os capítulos (título e primeira palavra), o título e o autor.

- **.rsvp** (formato do Nano):
  - as linhas `@rsvp`, `@title`, `@author`, `@chapter <título>` e `@para` (quebra de parágrafo) viram metadados ou estrutura;
  - as outras linhas que começam com `@` (`@source`, `@language`, `@direction`, `@writing`, `@converter`) são ignoradas;
  - o resto é texto, quebrado em palavras por espaço em branco;
  - referência: `src/library/IndexedBook.cpp` e `companion/conversion/.../RsvpWriter.kt`.
- **EPUB:**
  - abre o zip (por exemplo, `love.filesystem.mount` de um `FileData` lido com `io.open`), lê `META-INF/container.xml`, depois o OPF e segue o spine;
  - os títulos dos capítulos vêm do `nav.xhtml` (EPUB 3) ou do `toc.ncx` (EPUB 2); na falta deles, do primeiro `h1`–`h3` de cada item do spine;
  - no XHTML, `p`, `div`, `h1`–`h6`, `li`, `blockquote` e `br` viram parágrafos; `script`, `style` e `head` são ignorados; as entidades são decodificadas (nomeadas comuns e numéricas).
- **TXT:**
  - detecta UTF-8 (com BOM ou válido); se não for, decodifica como CP1252;
  - linha em branco separa parágrafos;
  - capítulos seguem a heurística do Nano (`#`, `Chapter`, `Part`, `Book`, até 64 caracteres) mais `Capítulo`, `CAPÍTULO`, `Parte` e `Livro`.
- **Normalização:** mesma intenção do `TextNormalizer.cpp` do Nano (espaços, hifenização suave, aspas).
- **Cache:** o livro processado é guardado em `dados/cache/` com a chave caminho + tamanho + data de modificação. Na segunda abertura, carrega do cache.

### 7.6 Motor de ritmo (porte fiel do `ReadingLoop.cpp`)

- Intervalo base = 60000 / WPM ms. Duração = base + bônus.
- O bônus é a soma de três percentuais aplicados aos atrasos configuráveis:
  - **comprimento** sobre `longWordDelayMs`;
  - **complexidade** sobre `complexWordDelayMs`;
  - **pontuação** sobre `punctuationDelayMs`.
- Os três atrasos valem 200 ms por padrão, com faixa de 0 a 600 e passo de 50.
- Constantes copiadas de `ReadingLoop.cpp`:
  - palavra longa: 6/9/12% por caractere acima de 6/10/14, máximo de 170%;
  - compostos: 14% por junção e 18% se a palavra for longa; conector técnico: 8%;
  - sílabas: 10% por grupo acima de 2, máximo de 50%;
  - complexidade: maiúsculas 14%, misto letra e dígito 22%, numérico 10%, conectores densos 12%, máximo de 85%;
  - pontuação: vírgula 45%, travessão 60%, `;` e `:` 80%, reticências 110%, ponto 135%, `!` e `?` 150%.
- Também são portadas: as regras de abreviação (lista conhecida, iniciais com ponto, palavras de até 2 letras, palavras de até 4 letras quando a seguinte começa em minúscula), os caracteres finais ignorados e o catch-up de até 4 palavras.
- **Unicode:** `isWordCharacter`, `isLetter`, `isVowel` (inclui vogais acentuadas Latin-1), maiúsculas e minúsculas, conforme o `UnicodeText.h`, no mínimo para Latin-1 e Latin Extended-A.
- **WPM:** padrão de 300, faixa de 10 a 1000. O `adjustWpm` é idêntico ao do Nano (passo de 10 até 100, de 25 acima, com a trava em 100 na transição).
- **Letra de foco:** `focusOffset` do Nano. Ordinal pelo número de caracteres de palavra: até 1 → 0; até 5 → 1; até 9 → 2; até 13 → 3; acima disso → 4.
- **Navegação:** frase anterior e seguinte (`rewindSentence` e `skipSentence`), parágrafo, capítulo e posição exata.

### 7.7 Telas e botões

Telas: **Biblioteca**, **Leitura**, **Página**, **Capítulos**, **Ajustes** e **Mensagem**.

Leitura (aprovada pelo Arthur):

```
┌──────────────────────────────────────────────┐
│ Dom Casmurro · Capítulo 3          ▮▮▮▯ 14:32 │
│                     │                        │
│              inexpl[i]cável                  │
│                     │                        │
│ 350 ppm   ▓▓▓▓▓▓▓░░░░░░░░   faltam 2h10      │
└──────────────────────────────────────────────┘
```

- A palavra é desenhada de modo que o centro da letra de foco caia na âncora (guias verticais). A âncora fica a 50% da largura por padrão e pode ser ajustada.
- A letra de foco é destacada em cor (pode ser desligado).
- No rodapé ficam o WPM, a barra de progresso e o tempo restante, estimado pelo WPM atual.

| Botão | Ação |
|---|---|
| A | play e pausa |
| ↑ / ↓ | WPM + / − (`adjustWpm`) |
| ← / → | frase anterior e próxima |
| L1 / R1 | parágrafo anterior e próximo |
| L2 / R2 | capítulo anterior e próximo |
| X | visão de página (parágrafo atual com a palavra marcada; ← → percorre parágrafos; A volta a ler dali) |
| Y | lista de capítulos |
| Start | ajustes |
| B | volta (para a biblioteca ou para o ES); salva o progresso |
| Select+Start | saída de emergência |

- Botões de navegação seguros repetem enquanto pressionados.
- Ajustes: tamanho da fonte, fonte (Atkinson Hyperlegible como padrão, Literata, OpenDyslexic), tema escuro ou claro, as três pausas, posição da âncora, destaque da letra de foco ligado ou desligado, e "Remover sistema Livros".
- A biblioteca lista `/roms/books` (sem subpastas na v1), com o título (dos metadados ou do nome do arquivo) e o percentual lido. O topo tem "Continuar: <último livro>".
- Teclado para testes no PC: setas, Espaço (A), Esc (B), Enter (Start), PageUp/PageDown (L1/R1), Tab (X), C (Y).

### 7.8 Persistência

- **Configurações globais** em `dados/config.lua` (ou JSON).
- **Progresso por livro** em `dados/progresso/`, com a chave caminho relativo + tamanho do arquivo: índice da palavra, WPM e data da última leitura.
- O progresso é gravado ao pausar, ao sair, ao trocar de capítulo e a cada 10 s de leitura. A gravação é atômica (grava num temporário e renomeia), para sobreviver a um desligamento brusco.

### 7.9 Instalação neste cartão (depois do backup)

Pelo PC, o script `instalar-no-cartao.sh` monta a EASYROMS pelo udisks (sem sudo) e copia `ports/Leitor RSVP.sh`, `ports/leitor-rsvp/` e `books/`. Ele **não** toca na partição root. O registro do sistema "Livros" acontece no console, na primeira abertura do atalho em Ports (7.4), e esse mesmo caminho vale para o firmware futuro.

## 8. Verificação

1. **Paridade do ritmo:** um harness C++ compilado no PC (g++ 15 está disponível) inclui o `ReadingLoop.cpp` do Nano com stubs mínimos e gera a duração de cada palavra de um corpus fixo (PT e EN, com pontuação, abreviações, números, maiúsculas e palavras compostas), para vários valores de WPM e de atraso. A versão em Lua tem que bater **exatamente**, em milissegundos inteiros. O mesmo vale para `focusOffset` e `adjustWpm`.
2. **Formatos:** testes com arquivos de exemplo. O EPUB 2 e o EPUB 3 de domínio público ficam como fixtures geradas localmente. TXT em UTF-8 com BOM, sem BOM e em CP1252; .rsvp com os vetores de `companion/testdata/conversion/*.rsvp`.
3. **No PC:** rodar o app no LÖVE 11.x em 640×480 com teclado. O PC não tem LÖVE nem Lua instalados; é preciso instalar (pede a senha do sudo ou o download de um AppImage, com o OK do Arthur).
4. **No console** (critérios de aceite):
   - Ports → Leitor RSVP abre a biblioteca em cerca de 2 s;
   - depois do registro e de reiniciar o ES, "Livros" aparece com os livros, e marcar favorito funciona;
   - um EPUB de cerca de 300 páginas mostra a primeira palavra em menos de 3 s na primeira vez e em menos de 1 s depois;
   - leitura fluida a 300 e a 600 ppm;
   - o progresso volta exato depois de sair e depois de desligar no botão;
   - Select+Start sempre volta ao ES;
   - os acentos aparecem certos, e o TXT em Latin-1 é decodificado;
   - nada muda fora das pastas da seção 7.1, além do bloco no `es_systems.cfg` e da cópia dele.

## 9. Ordem e segurança

- O backup integral do cartão (`scripts/backup-cartao.sh`) termina **antes** de qualquer gravação no cartão. O desenvolvimento e os testes no PC acontecem enquanto ele roda.
- Toda alteração no `es_systems.cfg` tem uma cópia e um caminho de volta.

## 10. Fica a critério de quem constrói

- A divisão em módulos Lua e o formato do cache e do progresso.
- As medidas, cores e espaçamentos exatos (seguir o tema escuro padrão do Nano em `themes/night.toml`).
- Os tempos de repetição dos botões, a heurística exata de títulos no TXT e a decodificação de entidades além das comuns.
- O texto do livro de exemplo e a arte do pôster "Livros" (uma imagem simples gerada localmente, no tamanho de `_art/posters/videos.jpg`).
- Os detalhes do `.gptk` usado só para a saída de emergência.
