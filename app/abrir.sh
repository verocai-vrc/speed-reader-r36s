#!/bin/bash
# Lançador do Leitor RSVP no ArkOS. Chamado pelo sistema "Livros" do ES (com o livro) ou pelo
# atalho em Ports (sem argumentos). LEITOR_LOVE troca o executável do LÖVE (usado nos testes).
APPDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# A raiz (/roms ou /roms2) é deduzida pelo próprio app a partir de APPDIR (<raiz>/ports/leitor-rsvp).

LOVE="${LEITOR_LOVE:-}"
if [ -z "$LOVE" ]; then
    if [ -x /opt/love2d/love ]; then LOVE=/opt/love2d/love; else LOVE="$(command -v love || true)"; fi
fi
if [ -z "$LOVE" ] || [ ! -x "$LOVE" ]; then
    msg="Leitor RSVP: LÖVE não encontrado (/opt/love2d/love)."
    echo "$msg" >&2
    { [ -w /dev/tty1 ] && echo "$msg" > /dev/tty1; } 2>/dev/null || true
    exit 1
fi

export LD_LIBRARY_PATH="/opt/love2d/lib:${LD_LIBRARY_PATH:-}"
[ -f /opt/love2d/gamecontrollerdb.txt ] && export SDL_GAMECONTROLLERCONFIG_FILE=/opt/love2d/gamecontrollerdb.txt

if command -v perfnorm >/dev/null 2>&1; then sudo -n perfnorm >/dev/null 2>&1 || true; fi

GPTK=""
for g in /opt/love2d/gptokeyb /opt/inttools/gptokeyb; do [ -x "$g" ] && GPTK="$g" && break; done
if [ -n "$GPTK" ] && [ -z "${LEITOR_LOVE:-}" ]; then
    sudo -n chmod 666 /dev/uinput 2>/dev/null || true
    "$GPTK" -1 "love" -c "$APPDIR/saida.gptk" >/dev/null 2>&1 &
    GPTK_PID=$!
fi

# A suspensão automática do ArkOS dormiria o console no meio da leitura (o RSVP não usa botões): o próprio leitor
# cuida do descanso. Ela volta quando o leitor fecha, por qualquer motivo.
# No boot (gancho do ES) ela pode estar habilitada mas ainda na fila para começar: um stop cancela essa partida
# (--no-block: o boot nunca espera por ele).
AUTOSUSP=""
if command -v systemctl >/dev/null 2>&1; then
    if systemctl is-active --quiet autosuspend 2>/dev/null; then
        sudo -n systemctl stop autosuspend >/dev/null 2>&1 && AUTOSUSP=1
    elif systemctl is-enabled --quiet autosuspend 2>/dev/null; then
        sudo -n systemctl stop --no-block autosuspend >/dev/null 2>&1 && AUTOSUSP=1
    fi
fi
religar() { [ -n "$AUTOSUSP" ] && sudo -n systemctl start autosuspend >/dev/null 2>&1; AUTOSUSP=""; }
trap religar EXIT

DADOS="$APPDIR/dados"
DIAG="$DADOS/diag"
mkdir -p "$DIAG"
kernel_log() { dmesg 2>/dev/null || sudo -n dmesg 2>/dev/null; }

# Diagnóstico de reinícios (ver README). O log da vez anterior vira diag/log-1.txt (guarda 5): se o console caiu,
# o leitor reabre no boot e não apaga o que aconteceu antes.
if [ -s "$DADOS/log.txt" ]; then
    for n in 4 3 2 1; do [ -f "$DIAG/log-$n.txt" ] && mv -f "$DIAG/log-$n.txt" "$DIAG/log-$((n + 1)).txt"; done
    mv -f "$DADOS/log.txt" "$DIAG/log-1.txt"
fi
# Uma vez por boot: o dmesg (o PMIC diz por que ligou e por que desligou da última vez) e o pstore (log do kernel
# anterior, se ele caiu sem cortar a energia). Ficam os 10 boots mais recentes.
bootid="$(cut -c1-8 "${LEITOR_BOOT_ID:-/proc/sys/kernel/random/boot_id}" 2>/dev/null)"
if [ -n "$bootid" ] && ! ls -d "$DIAG"/boot-*-"$bootid" >/dev/null 2>&1; then
    bootdir="$DIAG/boot-$(date +%Y%m%d-%H%M%S)-$bootid"
    mkdir -p "$bootdir/pstore"
    kernel_log > "$bootdir/dmesg.txt"
    pstore="${LEITOR_PSTORE:-/sys/fs/pstore}"
    cp -r "$pstore/." "$bootdir/pstore/" 2>/dev/null || sudo -n cp -r "$pstore/." "$bootdir/pstore/" 2>/dev/null
    rmdir "$bootdir/pstore" 2>/dev/null # vazia: o kernel anterior não deixou nada
    ls -1d "$DIAG"/boot-* 2>/dev/null | sort | head -n -10 | while IFS= read -r velho; do rm -rf -- "$velho"; done
    sync
fi

"$LOVE" "$APPDIR" "$@" > "$DADOS/log.txt" 2>&1
status=$?
{
    echo "[abrir] LÖVE saiu com status $status em $(date '+%Y-%m-%d %H:%M:%S'), ligado há $(cut -d' ' -f1 /proc/uptime 2>/dev/null) s"
    # 137 = morto (memória acabou?), 139 = falha de segmentação: o fim do dmesg diz quem matou
    [ "$status" -ne 0 ] && kernel_log | tail -n 40
} >> "$DADOS/log.txt" 2>/dev/null
sync
religar

if [ -n "${GPTK_PID:-}" ]; then kill "$GPTK_PID" 2>/dev/null || sudo -n kill -9 "$GPTK_PID" 2>/dev/null || true; fi
{ [ -w /dev/tty1 ] && printf '\033c' > /dev/tty1; } 2>/dev/null || true
exit $status
