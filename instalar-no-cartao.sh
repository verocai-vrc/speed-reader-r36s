#!/usr/bin/env bash
# Instala o Leitor RSVP na partição EASYROMS do cartão do R36S, pelo PC. Não toca na partição root:
# o registro do sistema "Livros" no EmulationStation acontece no console, na primeira abertura.
#
# Uso: bash instalar-no-cartao.sh [--livros ARQUIVO_OU_PASTA]... [--sem-backup] [--destino DIR]
#   --livros      copia .epub, .txt e .rsvp (de uma pasta, sem subpastas) para books/; pode repetir
#   --sem-backup  instala mesmo sem a imagem de backup em ../cartao-fabrica
#   --destino     instala numa pasta qualquer em vez do cartão (para testes; dispensa o backup)
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
EXEMPLO="Bem-vindo ao Leitor RSVP.txt"
SEM_BACKUP=0
DESTINO=""
LIVROS=()

uso() { sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; }
while [ $# -gt 0 ]; do
    case "$1" in
        --sem-backup) SEM_BACKUP=1 ;;
        --livros) LIVROS+=("${2:?--livros precisa de um caminho}"); shift ;;
        --destino) DESTINO="${2:?--destino precisa de uma pasta}"; shift ;;
        -h|--help) uso; exit 0 ;;
        *) echo "Opção desconhecida: $1" >&2; uso >&2; exit 2 ;;
    esac
    shift
done

if [ -z "$DESTINO" ]; then
    if [ "$SEM_BACKUP" = 0 ] && ! ls "$AQUI"/../cartao-fabrica/*.img.zst.sha256 >/dev/null 2>&1; then
        echo "ERRO: não achei o backup do cartão (cartao-fabrica/*.img.zst.sha256)." >&2
        echo "Rode antes: bash scripts/backup-cartao.sh <dispositivo>   (ou use --sem-backup)" >&2
        exit 1
    fi
    DEV="$(lsblk -rno PATH,LABEL | awk '$2 == "EASYROMS" { print $1; exit }')"
    [ -n "$DEV" ] || { echo "ERRO: não achei a partição EASYROMS. O cartão está no leitor?" >&2; exit 1; }
    MNT="$(lsblk -no MOUNTPOINT "$DEV" | head -n1)"
    if [ -z "$MNT" ]; then
        udisksctl mount -b "$DEV" >/dev/null
        MNT="$(lsblk -no MOUNTPOINT "$DEV" | head -n1)"
    fi
    [ -n "$MNT" ] && [ -w "$MNT" ] || { echo "ERRO: EASYROMS ($DEV) não está montada com escrita." >&2; exit 1; }
    [ -d "$MNT/ports" ] || { echo "ERRO: $MNT não parece a EASYROMS do ArkOS (sem ports/)." >&2; exit 1; }
    DESTINO="$MNT"
    echo "Cartão: $DEV montado em $MNT"
fi
mkdir -p "$DESTINO"

# Lista de livros a copiar.
ARQS=()
for l in "${LIVROS[@]}"; do
    if [ -d "$l" ]; then
        while IFS= read -r -d '' f; do ARQS+=("$f"); done \
            < <(find "$l" -maxdepth 1 -type f \( -iname '*.epub' -o -iname '*.txt' -o -iname '*.rsvp' \) -print0 | sort -z)
    elif [ -f "$l" ]; then
        ARQS+=("$l")
    else
        echo "ERRO: livro não encontrado: $l" >&2; exit 1
    fi
done

precisa=$(du -sb --exclude=dados "$AQUI/app" | cut -f1)
for f in "${ARQS[@]}"; do precisa=$((precisa + $(stat -c %s "$f"))); done
livre=$(df -B1 --output=avail "$DESTINO" | tail -n1)
[ "$livre" -gt "$precisa" ] || { echo "ERRO: espaço insuficiente em $DESTINO." >&2; exit 1; }

# FAT/exFAT: sem dono nem permissões; datas com 2 s de precisão.
RS=(rsync -rt --modify-window=2)
mkdir -p "$DESTINO/ports/leitor-rsvp" "$DESTINO/books"
"${RS[@]}" --delete --exclude dados/ "$AQUI/app/" "$DESTINO/ports/leitor-rsvp/"
"${RS[@]}" "$AQUI/ports/Leitor RSVP.sh" "$DESTINO/ports/"
[ -e "$DESTINO/books/$EXEMPLO" ] || "${RS[@]}" "$AQUI/app/exemplo/$EXEMPLO" "$DESTINO/books/"
for f in "${ARQS[@]}"; do
    echo "  livro: $(basename "$f")"
    "${RS[@]}" "$f" "$DESTINO/books/"
done
sync

# Verificação byte a byte do que foi copiado.
erro=0
diff -rq --exclude=dados "$AQUI/app" "$DESTINO/ports/leitor-rsvp" || erro=1
cmp -s "$AQUI/ports/Leitor RSVP.sh" "$DESTINO/ports/Leitor RSVP.sh" || { echo "difere: Leitor RSVP.sh"; erro=1; }
for f in "${ARQS[@]}"; do
    cmp -s "$f" "$DESTINO/books/$(basename "$f")" || { echo "difere: $(basename "$f")"; erro=1; }
done
[ "$erro" = 0 ] || { echo "ERRO: a cópia não confere." >&2; exit 1; }
echo "INSTALADO_OK em $DESTINO: ports/leitor-rsvp, ports/Leitor RSVP.sh e ${#ARQS[@]} livro(s) em books/."
