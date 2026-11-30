# Rodada 3: energia, relógio, bateria e dicionário — design

Data: 2026-11-29. Branch: `feat/rodada-3` (a partir da `main`, b29824c).
O Arthur listou oito revisões, aprovou todas as propostas e sugestões do brainstorm, escolheu o R3 como botão de
consulta, pediu o cursor na visão de página pelo analógico direito e a opção da barra de progresso por capítulo.
O resto do "como" ficou comigo e está marcado como **minha decisão**.

## 1. Intenção

O R36S é o Kindle do Arthur. Hoje ele desliga o console toda vez que para de ler, porque não confia no modo de tela
bloqueada, e ao ligar precisa navegar até o leitor. A rodada 3 faz o console se comportar como um leitor de livros:
liga direto no livro, dorme quando largado e acorda onde parou, mostra bateria e hora confiáveis, e explica palavras
como o dicionário do Kindle.

## 2. Objetivos

1. **Energia:** o leitor impede a suspensão automática do ArkOS durante a leitura e passa a cuidar do descanso
   (escurecer e dormir quando largado); ao acordar, a leitura está pausada e mostra a frase anterior; em repouso o app
   quase não usa a CPU; o console se desliga sozinho se ficar dormindo por horas demais.
2. **Ligar direto no leitor**, por um ajuste; Select + Start leva ao EmulationStation como hoje.
3. **Bateria:** número igual ao do sistema; porcentagem ao lado do ícone com a leitura pausada; ícone de carregando;
   estimativa de horas de leitura que a bateria ainda dá.
4. **Relógio:** tela "Data e hora" que acerta o relógio e o fuso **do sistema**, para leitor e EmulationStation
   mostrarem a mesma hora; aviso quando o relógio está claramente errado.
5. **Biblioteca:** "42% · p. 89/624" na linha do livro.
6. **Barra de progresso:** livro inteiro (como hoje) ou capítulo atual.
7. **Cursor na visão de página** movido pelo analógico direito: escolher a palavra a consultar ou o ponto de onde
   voltar a ler.
8. **Dicionário** (R3 = Consultar): definição da palavra em português (pt-br) ou inglês (en-us), com o idioma do
   livro; a nota de rodapé no mesmo painel; lista das palavras consultadas.
9. **Diagnóstico:** uma tela com bateria, tensão, hora, fuso, RTC e o estado dos ganchos no sistema.

## 3. Fora do escopo

- Tradução entre idiomas (inglês → português). O formato do dicionário aceita um terceiro arquivo depois.
- Mudar o kernel, o .dtb ou o modo de suspensão do RK3326. Usamos a suspensão que o ArkOS já tem.
- Wi-Fi ou NTP. O relógio é acertado à mão.
- Busca de texto no livro, PDF, negrito e cores do livro.
- As três regras pendentes da rodada 1 (imagens do começo, anúncios "Leia também", regra dos 80%).

## 4. Antiobjetivos (fracasso mesmo que "funcione")

- **Mudar o ritmo das palavras.** `pacing.wordDurationMs` não muda; o teste de paridade passa sem alteração.
- **Perder progresso** ao dormir, acordar, desligar sozinho ou acabar a bateria: grava antes de cada suspensão e
  antes de desligar.
- **Deixar o console sem suspensão automática** depois de sair do leitor (o serviço do ArkOS volta sempre, inclusive
  se o leitor travar), ou **dormir no meio de uma leitura** que está rolando.
- **Quebrar o boot.** O gancho no sistema é pequeno, marcado, com cópia do original e desfeito pelo próprio ajuste;
  se o leitor não existir mais no cartão, o boot segue direto para o EmulationStation. O BaRT (segurar A ao ligar)
  continua funcionando.
- **Conflito de botões:** nenhum botão muda de função, exceto o R3 (decidido pelo Arthur). O analógico direito, que
  hoje não faz nada, ganha funções só onde não colide com nada.
- **Travar a leitura** numa consulta lenta: a busca no dicionário não pode passar de ~150 ms no console.
- **Colocar dados de terceiros no git:** os dicionários são gerados no PC e copiados para o cartão, nunca commitados.

## 5. Restrições e fatos do sistema

Fatos levantados na cópia do sistema do cartão de fábrica (`cartao-fabrica/r36s-fabrica-2026-11-13.img.zst`, ArkOS
2.0 05312025). O cartão em uso pode ter mudado depois disso; o leitor confere tudo em tempo de execução.

- O usuário `ark` tem `sudo` sem senha (`ark ALL=NOPASSWD: ALL`). O app já usa `sudo -n` no lançador.
- **Botão de energia:** o `ogage` (serviço `oga_events`) roda `/usr/local/bin/pause.sh` no toque, que faz
  `sudo systemctl suspend` (ou desliga, se existir `~/.config/.SWAPPOWERANDSUSPEND`). O app não vê esse botão.
- **Suspensão automática:** o serviço `autosuspend` roda `/usr/local/bin/auto_suspend.py`, que suspende depois de
  `~/.config/.TIMEOUT` minutos (5 no cartão) sem evento de controle, exceto carregando ou com `kodi-gbm`/`ffplay`
  rodando. Na leitura RSVP isso dorme o console no meio do livro.
- **Sono:** o .dtb ativo tem `rockchip-suspend` com `sleep-mode-config = 0x20702` (ARM desligado, PLLs e oscilador
  desligados) e `wakeup-config = 0x85`. Consumo real dormindo: não medido.
- **Bateria:** EmulationStation e leitor leem o mesmo `/sys/class/power_supply/battery/capacity` (o ES mostra ícone,
  ou ícone e texto, e o menu mostra `BAT: xx%`). Status em `.../battery/status` (`Charging`, `Discharging`,
  `Full`, `Not charging`); tensão em `.../voltage_now` (µV).
- **Relógio:** `/etc/localtime` aponta para `Etc/UTC`; `/etc` tem modo 777 e o link é do usuário `ark`. O menu
  TIMEZONE do ES troca o fuso com `ln -sf /usr/share/zoneinfo/<fuso> /etc/localtime`. O ES formata a hora com
  `localtime` + `%H:%M`, igual ao `os.date` do leitor. Existem `/sbin/hwclock` e `/usr/sbin/rtcwake`; o .dtb não
  tem nó de RTC (o RTC do PMIC RK817 pode existir assim mesmo; conferir `/sys/class/rtc/rtc0` no console).
- **Boot:** `emulationstation.service` (User=ark) roda `/usr/bin/emulationstation/emulationstation.sh` (modo 777).
  O script testa o botão A (BaRT) e depois roda o ES num laço. `oga_events` vem `After=emulationstation.service`.
- **LÖVE 11.4** em `/opt/love2d/love`, com `love.data.compress/decompress` e FFI do LuaJIT.
- O instalador faz `rsync --delete --exclude dados/` em `ports/leitor-rsvp/`.

## 6. Abordagens consideradas

| Tema | Opções | Escolhida e por quê |
|---|---|---|
| Ligar no leitor | (a) gancho no `emulationstation.sh`; (b) serviço systemd próprio antes do ES; (c) Quick Mode do ArkOS | **(a)**: o ES só abre depois que o leitor fecha, o `ogage` (botão de energia) já está rodando, o BaRT continua antes. (b) exige mexer no `oga_events` para o botão de energia funcionar. (c) muda o sistema todo, jogos inclusive. |
| Suspensão automática do ArkOS | (a) parar o serviço `autosuspend` enquanto o leitor roda e o leitor cuida do descanso; (b) simular atividade de controle; (c) processo fantasma chamado `ffplay` | **(a)**: limpo e reversível; o lançador religa o serviço ao sair, mesmo se o app travar. (b) e (c) são gambiarras frágeis. |
| Botão do dicionário | (a) R3 vira Consultar; (b) X duas vezes | **(a)**, escolha do Arthur: um aperto, e o polegar já está no analógico direito. |
| Dados do dicionário | (a) reader.dict (Wikcionário, CC BY-SA 4.0); (b) WordNet (só inglês); (c) StarDict de terceiros | **(a)**: os dois idiomas no mesmo formato, com formas flexionadas (conferido: "correram" → correr, "ran" → run, "mice"). (b) não reconhece flexões e não tem português. (c) tem licença incerta. |
| Formato no cartão | (a) índice ordenado + busca binária direto no arquivo; (b) carregar tudo na memória; (c) SQLite | **(a)**: o inglês tem 174 MB de origem, não cabe no orçamento de memória; não há SQLite no LÖVE do ArkOS. |

## 7. Botões

Nada muda além do que está marcado como **novo** ou **muda**.

### 7.1 Na leitura

| Botão | Ação |
|---|---|
| R3 | **muda:** Consultar a palavra atual (dicionário, e a nota se a frase tiver). Pausa a leitura. |
| Analógico direito ← / → | **novo**, só com a leitura pausada: volta ou avança uma palavra |
| Analógico direito ↑ / ↓ | nada |
| Todos os outros | como hoje (A, direcional, L1/R1, L2/R2, X, Y, Select, Start, B, L3, analógico esquerdo = direcional) |

Uma palavra que o analógico direito acabou de mover não dispara o R3 sem querer: um clique do R3 até 250 ms depois de
o analógico direito sair do centro é ignorado (**minha decisão**).

### 7.2 Na visão de página (X)

| Botão | Ação |
|---|---|
| Analógico direito ← / → | **novo:** cursor uma palavra para trás ou para frente; passa para o parágrafo vizinho |
| Analógico direito ↑ / ↓ | **novo:** cursor para a linha de cima ou de baixo (a palavra mais perto na horizontal); passa para o parágrafo vizinho |
| A | **muda:** ler a partir do cursor (hoje: a partir da palavra atual) |
| R3 | **muda:** Consultar a palavra do cursor (dicionário, e as notas do parágrafo) |
| ← / → | parágrafo anterior e seguinte (como hoje); o cursor vai para a primeira palavra do parágrafo |
| ↑ / ↓, L1 / R1 | rolar (como hoje); se o cursor sair da tela, ele desce ou sobe para a primeira ou última linha visível |
| Y, B | como hoje |

O cursor começa na palavra atual da leitura. Se o cursor sair dela, a palavra atual continua marcada com um sublinhado
discreto, e o cursor tem a caixa de destaque de hoje. Segurar o analógico repete como o direcional (350 ms, depois a
cada 90 ms). Na espiada (X segurado) não há cursor.

### 7.3 Na tela de imagem e de tabela

| Botão | Ação |
|---|---|
| Analógico direito | **novo:** move a imagem com zoom, ou rola a tabela, como o direcional e o analógico esquerdo |

### 7.4 No painel Consultar

| Botão | Ação |
|---|---|
| L1 / R1 | trocar de aba: Português · English · Nota (a aba Nota só existe se houver nota) |
| ↑ / ↓ | rolar (com repetição) |
| ← / → | verbete anterior e seguinte quando há mais de um (ex.: "foi" → ser, ir), ou nota anterior e seguinte |
| A, B | fechar e voltar para onde estava (leitura pausada ou página) |

A aba que abre primeiro: **Nota** se houver nota na frase atual ou na anterior (a mesma regra do R3 de hoje); senão, o
dicionário do idioma do livro. Trocar de aba de dicionário num livro grava esse idioma como o do livro.

### 7.5 Mapa dos botões e dicas

O mapa (segurar Select) troca "R3 nota" por "R3 consultar" e ganha "analógico direito: palavra". As dicas da leitura
pausada trocam "R3 nota" por "R3 consultar", sempre visível. A visão de página mostra "R3 consultar" e o analógico.

### 7.6 Entrada

`input.lua` passa a tratar `rightx` e `righty` com os nomes `rleft`, `rright`, `rup`, `rdown`, com a mesma histerese
(0,6 / 0,3) e repetição do direcional. O analógico esquerdo continua igual ao direcional. O `saida.gptk` não mapeia
analógicos; conferir no console que o `gptokeyb` não gera teclas com o analógico direito (se gerar movimento de
mouse, o app ignora).

## 8. Funcionalidades

### 8.1 Energia

**Suspensão automática do ArkOS.** O `abrir.sh` anota se o serviço `autosuspend` está ativo
(`systemctl is-active`), para com `sudo -n systemctl stop autosuspend` antes de abrir o LÖVE e, depois que o LÖVE
termina por qualquer motivo, religa com `sudo -n systemctl start autosuspend` se estava ativo. Sem `sudo` ou sem o
serviço, segue em frente (no PC os testes simulam os dois).

**Descanso do leitor.** Novo ajuste em Sistema, "Dormir quando largado": `Igual ao sistema (5 min)` (lê
`~/.config/.TIMEOUT`; sem o arquivo, 10 min), `5`, `10`, `15`, `30 min`, `Nunca`. Padrão: igual ao sistema.
- "Largado" = nenhum botão por esse tempo **e** a leitura não está rolando (vale em qualquer tela do app). Enquanto a
  leitura rola, nunca dorme: ela vai parar sozinha no timer, no fim do capítulo (se configurado) ou no fim do livro.
- 30 s antes de dormir, a tela escurece para o brilho mínimo (5%). Qualquer botão volta o brilho e conta como
  atividade, sem fazer mais nada (o aperto só acorda).
- Para dormir: grava progresso, estatísticas e configuração, volta o brilho ao valor de antes (para acordar com a tela
  normal) e roda `sudo -n systemctl suspend`.
- Carregando (status `Charging` ou `Full`), só escurece, não dorme (como o ArkOS).
- Sem `sudo`, só escurece.

**Ao acordar.** O app detecta que o sistema dormiu quando o relógio de parede (`os.time()`) andou 10 s ou mais além
do relógio monotônico (`love.timer.getTime()`, que para durante a suspensão), entre dois quadros. Ao detectar: se a
leitura estava rolando (botão de energia no meio da leitura), pausa; reinicia a contagem do descanso; relê bateria e
hora na hora; e a leitura pausada mostra a frase anterior (o "contexto ao retomar" que já existe, aparecendo logo, sem
esperar `RESUME_CONTEXT_MS`).

**Repouso sem gastar CPU.** Hoje o app desenha 78 quadros por segundo o tempo todo. Com a leitura parada e nada
mudando, o laço principal passa a processar eventos a cada ~30 ms e redesenhar só depois de um evento, de uma mudança
visível (aviso que some, capa nova, carregamento) ou uma vez por segundo (relógio). Com a leitura rolando ou qualquer
animação, volta ao desenho a cada quadro. O mecanismo (um `love.run` próprio, cada tela dizendo se está ocupada) fica
com o builder; o requisito é: latência de botão ≤ 50 ms e nenhuma mudança visível no comportamento.

**Desligar se dormir demais.** Novo ajuste em Sistema, "Desligar se dormir mais de": `Nunca`, `6 h`, `12 h`, `24 h`.
Padrão: `12 h`. Só aparece se existir `/sys/class/rtc/rtc0/wakealarm`.
- Enquanto o app está aberto e acordado, ele mantém o despertador do RTC programado para agora + N horas (regrava a
  cada minuto: `echo 0` e depois o novo horário, via `sudo -n tee`). Assim, se o botão de energia puser o console
  para dormir, o RTC acorda o console depois de N horas.
- Ao acordar (detecção acima), se o tempo dormido for ≥ N h − 2 min, o app grava tudo e roda
  `sudo -n systemctl poweroff`. Senão, segue normal e reprograma.
- Ao sair do app, limpa o despertador (`echo 0`).
- Funciona só se o despertador do RTC acordar o RK3326 de verdade; o Diagnóstico tem um teste (8.9).

### 8.2 Ligar direto no leitor

Novo ajuste em Sistema, "Ao ligar o console": `EmulationStation` (padrão), `Leitor: último livro`,
`Leitor: biblioteca`.

- Ao escolher uma opção do leitor, o app grava `~/.config/leitor-rsvp-boot` com dois campos (modo e caminho do
  `abrir.sh` em `/roms` ou `/roms2`) e insere um gancho em `/usr/bin/emulationstation/emulationstation.sh`, no ramo
  normal (depois do teste do BaRT, antes do laço do ES), entre linhas marcadas `# leitor-rsvp: início` e
  `# leitor-rsvp: fim`. O gancho roda o leitor **uma vez por boot** (marca em `/dev/shm`), só se o arquivo de
  configuração e o `abrir.sh` existirem, e depois deixa o script seguir para o ES.
- Antes da primeira alteração, copia o original para `emulationstation.sh.antes-leitor-rsvp`. Escrita atômica (arquivo
  temporário e `mv`), preservando o modo. Com `sudo -n` se não tiver permissão de escrita.
- Voltar para `EmulationStation` tira o gancho (o arquivo fica igual ao original) e apaga o arquivo de configuração.
- A cada abertura do app com o ajuste ligado, confere o gancho; se uma atualização do ArkOS o apagou, reinstala e
  avisa uma vez ("O leitor voltou a abrir ao ligar").
- `Leitor: último livro` abre a biblioteca e, por cima, o último livro em leitura (`cfg.lastBook`), pausado, com o
  contexto. B volta à biblioteca (não é o modo "direto" do ES). Sem livro em leitura, abre a biblioteca.
- Sair do leitor (B na biblioteca ou Select + Start) leva ao EmulationStation, que abre como sempre.
- O gancho passa um argumento (`--boot`) para o app saber que foi aberto pelo boot.

### 8.3 Bateria

**Módulo único** `lib/battery.lua`, em `ctx.battery`, usado por todas as telas: lê `capacity`, `status` e
`voltage_now` a cada 10 s (hoje 30 s, e só na leitura), e na hora depois de acordar. A raiz é o primeiro item de
`/sys/class/power_supply` que contém "bat", como o ES faz (cai em `battery` se não achar). Os avisos de 10% e 5% e a
gravação de progresso com bateria fraca saem do `reader_screen` para cá.

**Resposta à divergência:** os dois leem o mesmo número do controlador de bateria; o leitor mostrava só um ícone,
atualizado a cada 30 s. Com o número ao lado e a leitura a cada 10 s, os dois batem (no máximo 10 s de diferença).

**Na leitura pausada:** "62%" à esquerda do ícone (fonte da barra de status). Com estimativa disponível,
"62% · ~5 h". Lendo, só o ícone (como hoje).

**Carregando:** com status `Charging`, um raio desenhado dentro do contorno da bateria (formas, sem fonte), com o
preenchimento atrás; com `Full`, o ícone cheio. Vale lendo e pausado, onde o ícone aparece.

**Estimativa de leitura.** Durante a descarga, com o app acordado, o módulo guarda amostras (hora, %) e calcula a
taxa de queda por hora de uso, descartando os trechos que incluem uma suspensão (a detecção de 8.1). A taxa fica
numa média móvel em `dados/bateria.txt`, para valer de uma sessão para outra. A estimativa só aparece depois de
medir pelo menos 3 pontos de queda. Formato: "~5 h" (2 h ou mais, horas inteiras), "~1h30", "~40 min". Também entra
no aviso de 10% ("Bateria em 10% · ~40 min de leitura").

### 8.4 Data e hora

**Resposta à divergência:** leitor e ES usam o mesmo relógio e o mesmo fuso. Diferenças aparecem quando o fuso é
trocado com o ES aberto (o ES só passa a usar o fuso novo quando reinicia) e, principalmente, porque sem internet o
relógio do console nunca é acertado: no cartão de fábrica o fuso é UTC (3 h à frente de Brasília) e os arquivos têm
datas de 2019. O app grava no `log.txt` e mostra no Diagnóstico a hora local, a hora UTC, o fuso e a hora do RTC,
para conferir no console.

**Tela "Data e hora"** (Ajustes → Sistema). Campos: Dia, Mês, Ano, Hora, Minuto e Fuso. ↑/↓ escolhem o campo, ←/→
mudam (com repetição), A aplica, B sai sem mudar. Começa com a hora atual e mostra, embaixo, como fica em UTC.
Fusos (**minha decisão**): Brasília (`America/Sao_Paulo`), Fernando de Noronha (`America/Noronha`), Manaus
(`America/Manaus`), Rio Branco (`America/Rio_Branco`), Lisboa (`Europe/Lisbon`), Nova York (`America/New_York`),
Londres (`Europe/London`), UTC (`Etc/UTC`). Só aparecem os que existem em `/usr/share/zoneinfo`.

Ao aplicar:
1. Fuso, se mudou: `sudo -n ln -sf /usr/share/zoneinfo/<fuso> /etc/localtime` (como o ES faz). O próprio app passa a
   usar o fuso novo na hora (via FFI: `setenv("TZ", ...)` e `tzset()`, porque a glibc guarda o fuso antigo).
2. Hora: `sudo -n date -s @<epoch>`, com o epoch calculado no fuso escolhido.
3. RTC, se existir `/dev/rtc0`: `sudo -n hwclock -w`, para a hora sobreviver ao desligar (enquanto houver bateria).
4. Aviso: "Hora ajustada" e, se o fuso mudou, "o EmulationStation usa o fuso novo depois de reiniciar".
Sem `sudo`, avisa que não foi possível e não muda nada.

**Relógio claramente errado:** se ao abrir o app o ano for anterior a 2025, mostra uma vez por sessão: "O relógio do
console parece errado (11/04/2019 13:30). A ajusta, B ignora." A abre a tela Data e hora.

### 8.5 Biblioteca: página atual e total

`reader_screen:save()` passa a gravar também `pageLabel` (rótulo da página da palavra atual, impressa "89" ou
virtual "~12"; nil se o livro não tem páginas). A linha do livro em leitura mostra no canto direito
"42% · p. 89/624" (ou "42% · ~p. 12/412"); sem página gravada (livro ainda não aberto nesta versão), só "42%". O
título encolhe para caber, como já encolhe para a porcentagem.

### 8.6 Barra de progresso

Novo ajuste em Tela, "Barra de progresso": `Livro inteiro` (padrão, como hoje) ou `Capítulo atual`. No modo
capítulo, a barra vai de 0 a 1 dentro do capítulo da palavra atual. A porcentagem do rodapé segue a barra:
"38% do capítulo" (**minha decisão**, para barra e número não se contradizerem); os rodapés de tempo continuam iguais.
Livro sem capítulos: livro inteiro.

### 8.7 Cursor na visão de página

Regras em 7.2. Implementação: `page_screen` ganha `cursor` (índice da palavra) separado de `reading` (a palavra atual
da sessão). As linhas já guardam a posição x de cada palavra; o movimento vertical escolhe a palavra da linha vizinha
cujo centro está mais perto do centro da palavra do cursor. Ao cruzar o fim do parágrafo, `show(p ± 1)` e o cursor vai
para a primeira (ou última) palavra. A rolagem acompanha o cursor (o cursor fica visível depois de cada movimento).
Parágrafos maiores que `WINDOW` (1500 palavras) movem a janela junto com o cursor.

### 8.8 Dicionário

**Dados.** reader.dict, versões sem etimologia, baixadas em 2026-11-29 para
`/home/arthur/R36S upgrade PCISMO/dicionarios-fonte/` (fora do repositório):

| Arquivo | Tamanho | Verbetes | Formas (linhas `&`) | Sem compressão | sha256 |
|---|---|---|---|---|---|
| `pt/dict-pt-pt-noetym.df.bz2` | 4,6 MB | 86 999 | 455 529 | 24 MB | `f4e14d91…1864d1` |
| `en/dict-en-en-noetym.df.bz2` | 34 MB | 851 612 | 629 383 | 174 MB | `c9ef9a66…51ec3` |

Formato DictFile: `@ verbete`, `: pronúncia` (opcional), `& forma` (zero ou mais), uma linha `<html>` com classe
gramatical (`<p><b>…</b></p>`), definições em `<ol><li>` (subacepções em listas aninhadas) e blocos de expressões e
sinônimos. Uma forma pode pertencer a vários verbetes ("foi" → ser e ir). Algumas entradas só remetem a outra
("vide adjetivação"). O inglês tem SVG de fórmulas em ~2 400 entradas. Licença dos dados: CC BY-SA 4.0
(reader.dict, a partir do Wikcionário).

**Conversão no PC:** `tools/dicionario.py` (Python 3, só biblioteca padrão), chamado com o `.df.bz2` e o código do
idioma, gera em `.dicionarios/` (ignorado pelo git) três arquivos por idioma:
- `<lang>.dat`: os verbetes em texto simples UTF-8, um após o outro. Marcação mínima própria (**minha decisão**):
  linha de classe gramatical, acepções numeradas "1." e subacepções "a.", rótulos entre parênteses mantidos, negrito e
  itálico removidos (ou marcados, se o builder achar barato desenhar), SVG e tabelas removidos, entidades HTML
  decodificadas. Pronúncia mantida numa linha própria (no português, só a BR quando houver BR e PT).
- `<lang>.idx`: linhas `chave\tdeslocamento,tamanho[;deslocamento,tamanho…]`, ordenadas por bytes, com uma chave por
  verbete e por forma. Chave = minúsculas, sem pontuação nas pontas, acentos mantidos. Verbetes com espaço
  (expressões) ficam fora do índice (aparecem dentro do verbete principal).
- `<lang>.fold`: o mesmo, com chaves sem acento, para a segunda tentativa.
- Orçamento: até 150 MB somando os dois idiomas no cartão. Se o inglês passar disso, o builder pode comprimir cada
  verbete com deflate (`love.data.decompress` no console) ou cortar acepções além da 12ª por classe.

**Instalação:** `instalar-no-cartao.sh` copia `.dicionarios/` para `ports/leitor-rsvp/dicionarios/` (fora do
`--delete` do app, só quando mudou), junto com um `LEIAME.txt` de licença e atribuição. Sem `.dicionarios/`, avisa
e segue. O README explica como baixar e converter.

**Busca no console** (`lib/dictionary.lua`):
1. Normaliza a palavra do livro: tira marcas invisíveis, pontuação e aspas das pontas, minúsculas.
2. Procura a chave no `.idx` por busca binária no arquivo (seek, ler até a próxima quebra de linha, comparar). Meta:
   ≤ 150 ms no console, ≤ 10 ms no PC. Um índice esparso em memória (uma chave a cada N linhas) é permitido se ajudar.
3. Sem resultado: tenta sem acento (`.fold`); depois, com hífen, a parte antes do hífen ("disse-lhe" → disse) e, no
   inglês, sem "'s" final.
4. Junta os verbetes (o verbete exato primeiro, depois os que têm a palavra como forma) e lê os textos do `.dat`.
5. Entrada que só remete ("vide X", "o mesmo que X"): mostra também o verbete X logo abaixo (um nível).
6. Sem nada: "Nenhuma definição para "xyz"" e as três chaves vizinhas no índice ("Parecidas: …").

**Idioma do livro:** detectado pelo texto ao abrir (conta palavras frequentes de cada idioma nas primeiras ~3 000
palavras: "de, que, não, uma, para, com…" × "the, and, of, to, is, that…"), gravado no progresso do livro
(`dictLang`) e trocado pelo Arthur com L1/R1 no painel. Sem cache novo (não muda `CACHE_VERSION`).

**Painel Consultar** (`ui/lookup_screen.lua`, tela cheia como a de nota): cabeçalho com a palavra e as abas; corpo
com o verbete na fonte de leitura (24 px), classe gramatical em destaque, acepções numeradas com recuo; rolagem com
barra; rodapé com as dicas. A aba Nota reaproveita o conteúdo da tela de nota de hoje. Esboço:

```
┌ cavalgaram ───────────── [Português] English  Nota ┐
│ cavalgar                         BR /ka.vaw.ˈgaʁ/  │
│ Verbo                                              │
│  1. andar a cavalo                                 │
│  2. montar sobre algo, escarranchar-se             │
│                                                    │
│ L1/R1 aba   ↑↓ rolar   ←→ verbete 1/2   B voltar   │
└────────────────────────────────────────────────────┘
```

Sem dicionário instalado: "Dicionário não instalado. No PC, rode o instalador com os dicionários (veja o README)."

**Palavras consultadas:** cada consulta com resultado grava (verbete, palavra do livro, idioma, posição, data) por
livro em `dados/`, uma vez por verbete (consultar de novo atualiza a data e a contagem), e exporta um texto
`dados/palavras/<título>.txt` ("verbete — 1ª acepção — p. 89"), como as marcas. O menu Navegar ganha a aba
**Palavras**, logo depois de Marcas: A abre a consulta de novo, X apaga (como na aba Marcas), ↑/↓ escolhem, e cada
linha mostra o verbete, a palavra do livro (se diferente), a página e a data.

### 8.9 Diagnóstico

Ajustes → Sistema → "Diagnóstico": tela de texto, rolável, também gravada no `log.txt` ao abrir o app:
- Bateria: %, status, tensão, taxa medida e estimativa.
- Relógio: hora local, UTC, fuso (`readlink /etc/localtime`), hora do RTC (`/sys/class/rtc/rtc0/date` e `time`).
- Suspensão automática do sistema: tempo configurado e se está parada pelo leitor.
- Ligar no leitor: ajuste, gancho presente ou não.
- Dicionários: instalados, número de chaves, tempo da última busca.
- Botão "Testar despertador" (A, só com RTC): programa o RTC para daqui a 60 s, avisa e põe o console para dormir; ao
  acordar mostra se acordou sozinho (tempo dormido ≈ 60 s) ou pelo botão.

## 9. Ajustes novos (resumo)

| Aba | Ajuste | Valores (padrão em negrito) |
|---|---|---|
| Tela | Barra de progresso | **Livro inteiro**, Capítulo atual |
| Sistema | Ao ligar o console | **EmulationStation**, Leitor: último livro, Leitor: biblioteca |
| Sistema | Dormir quando largado | **Igual ao sistema**, 5, 10, 15, 30 min, Nunca |
| Sistema | Desligar se dormir mais de | Nunca, 6 h, **12 h**, 24 h (só com RTC) |
| Sistema | Data e hora | abre a tela |
| Sistema | Diagnóstico | abre a tela |

## 10. Testes

Tudo no PC (`luajit tests/run.lua`, `tests/test_launch.sh`, `tests/test_instalar.sh`), sem tocar no sistema real:
- Entrada: eixos `rightx`/`righty` viram `rleft/rright/rup/rdown` com histerese e repetição; o esquerdo não muda.
- Página: movimentos do cursor (palavra, linha, troca de parágrafo, janela grande), A lê do cursor, rolagem puxa o
  cursor.
- Dicionário: um `.df` de fixture pequeno (feito à mão, com forma compartilhada, remissão, acento, hífen, expressão),
  convertido pelo `tools/dicionario.py` no próprio teste; busca exata, por forma, sem acento, por hífen, vizinhas,
  remissão; detecção de idioma; palavras consultadas e exportação.
- Bateria: pasta sysfs de fixture; leitura a cada 10 s; raio com `Charging`; estimativa (amostras com e sem
  suspensão no meio); textos "~5 h", "~1h30", "~40 min".
- Energia: detecção de suspensão (relógios simulados); contagem do descanso (não dorme lendo, escurece 30 s antes,
  não dorme carregando); despertador e desligar (comandos registrados por um `run` falso).
- Boot: instalar e tirar o gancho numa cópia do `emulationstation.sh` de fábrica (fixture); idempotente; arquivo
  igual ao original depois de tirar; script sem o ponto de inserção esperado → não mexe e avisa.
- Lançador: `autosuspend` parado e religado com `sudo` e `systemctl` falsos, inclusive quando o LÖVE sai com erro.
- Data e hora: cálculo do epoch por fuso, comandos gerados, aviso do ano < 2025.
- Biblioteca e barra: rótulo "42% · p. 89/624" e "~p.", barra e porcentagem por capítulo.
- Capturas novas com `tools/screenshot.sh`: painel Consultar, cursor na página, bateria na pausa (com raio), Data e
  hora, Diagnóstico.

## 11. Para conferir no console (o PC não consegue)

1. A suspensão automática não dorme o console lendo, e volta ao sair do leitor.
2. O botão de energia no meio da leitura: acorda pausado, com o contexto.
3. Consumo dormindo (bateria antes e depois de uma noite) e o teste do despertador do RTC.
4. A hora sobrevive a desligar e ligar (RTC com `hwclock -w`).
5. Ligar direto no leitor (o LÖVE abre a tela no boot, antes do ES; o tema do plymouth é de texto, então não deve
   disputar a tela), Select + Start para o ES, e o BaRT segurando A.
6. Tempo de uma consulta no dicionário inglês.
7. O analógico direito não gera teclas pelo `gptokeyb`.

## 12. Deixado para o builder

- O mecanismo do repouso sem desenho (8.1) e como cada tela diz que está ocupada.
- Detalhes do formato `.dat` (marcação mínima) e se comprime verbetes, dentro do orçamento de 150 MB.
- Layout fino do painel Consultar, do raio da bateria e da tela Data e hora, seguindo o visual atual (`draw.lua`).
- Onde guardar as palavras consultadas dentro de `dados/` (seguindo o padrão das marcas).
