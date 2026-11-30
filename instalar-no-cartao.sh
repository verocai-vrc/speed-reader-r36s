#!/usr/bin/env bash
# Instala o Leitor RSVP na partição EASYROMS do cartão do R36S, pelo PC. Não toca na partição root:
# o registro do sistema "Livros" no EmulationStation acontece no console, na primeira abertura.
#
# Uso: bash instalar-no-cartao.sh [--livros ARQUIVO_OU_PASTA]... [--dicionarios DIR] [--sem-backup] [--destino DIR]
#   --livros      copia .epub, .txt e .rsvp (de uma pasta, sem subpastas) para books/; pode repetir.
#                 .mobi, .azw3, .azw, .fb2, .docx e .odt viram EPUB com o ebook-convert do Calibre
#   --dicionarios pasta com os dicionários gerados por tools/dicionario.py (padrão: .dicionarios)
#   --sem-backup  instala mesmo sem a imagem de backup em ../cartao-fabrica
#   --destino     instala numa pasta qualquer em vez do cartão (para testes; dispensa o backup)
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
EXEMPLO="Bem-vindo ao Leitor RSVP.txt"
SEM_BACKUP=0
DESTINO=""
LIVROS=()
EBOOK_CONVERT="${LEITOR_EBOOK_CONVERT:-ebook-convert}"
CONV=""
trap '[ -z "$CONV" ] || rm -rf -- "$CONV"' EXIT

DICIONARIOS="${LEITOR_DICIONARIOS_DIR:-$AQUI/.dicionarios}"
uso() { sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; }
while [ $# -gt 0 ]; do
    case "$1" in
        --sem-backup) SEM_BACKUP=1 ;;
        --livros) LIVROS+=("${2:?--livros precisa de um caminho}"); shift ;;
        --destino) DESTINO="${2:?--destino precisa de uma pasta}"; shift ;;
        --dicionarios) DICIONARIOS="${2:?--dicionarios precisa de uma pasta}"; shift ;;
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
            < <(find "$l" -maxdepth 1 -type f \( -iname '*.epub' -o -iname '*.txt' -o -iname '*.rsvp' \
                -o -iname '*.mobi' -o -iname '*.azw3' -o -iname '*.azw' -o -iname '*.fb2' -o -iname '*.docx' \
                -o -iname '*.odt' \) -print0 | sort -z)
    elif [ -f "$l" ]; then
        ARQS+=("$l")
    else
        echo "ERRO: livro não encontrado: $l" >&2; exit 1
    fi
done

# Outros formatos viram EPUB numa pasta temporária. Um EPUB que já está no cartão não é refeito: o Calibre
# gera um arquivo um pouco diferente a cada vez, e o progresso de leitura depende do tamanho do arquivo.
converter() { case "${1,,}" in *.mobi|*.azw3|*.azw|*.fb2|*.docx|*.odt) return 0 ;; esac; return 1; }
FINAIS=()
avisou=0
declare -A JA=() # nomes que já vão para books/ sem conversão
for f in "${ARQS[@]}"; do converter "$f" || JA["$(basename "$f")"]=1; done
for f in "${ARQS[@]}"; do
    if ! converter "$f"; then FINAIS+=("$f"); continue; fi
    nome="$(basename "$f")"
    epub="${nome%.*}.epub"
    if ! command -v "$EBOOK_CONVERT" >/dev/null 2>&1; then
        [ "$avisou" = 1 ] || echo "Instale o Calibre para converter MOBI/AZW3/FB2/DOCX (pulando esses arquivos)."
        avisou=1
        echo "  pulado: $nome"
        continue
    fi
    if [ -n "${JA[$epub]:-}" ]; then
        echo "  pulado: $nome (já há $epub)"
        continue
    fi
    if [ -e "$DESTINO/books/$epub" ]; then
        echo "  já no cartão: $epub (de $nome)"
        continue
    fi
    [ -n "$CONV" ] || CONV="$(mktemp -d)"
    if [ -e "$CONV/$epub" ]; then
        echo "  pulado: $nome (outro arquivo já vira $epub)"
        continue
    fi
    echo "  convertendo: $nome"
    if "$EBOOK_CONVERT" "$f" "$CONV/$epub" >/dev/null 2>&1 && [ -s "$CONV/$epub" ]; then
        FINAIS+=("$CONV/$epub")
    else
        rm -f -- "$CONV/$epub"
        echo "  não converteu: $nome"
    fi
done
ARQS=("${FINAIS[@]}")

# Dicionários (só os arquivos gerados; ficam numa pasta à parte, que a cópia do app não apaga).
DICS=()
if [ -d "$DICIONARIOS" ]; then
    while IFS= read -r -d '' f; do DICS+=("$f"); done \
        < <(find "$DICIONARIOS" -maxdepth 1 -type f \( -name '*.idx' -o -name '*.fold' -o -name '*.dat' \) -print0 | sort -z)
fi
[ "${#DICS[@]}" -gt 0 ] || echo "Sem dicionários (rode tools/dicionario.py; veja o README)."

precisa=$(du -sb --exclude=dados "$AQUI/app" | cut -f1)
for f in "${ARQS[@]}" "${DICS[@]}"; do precisa=$((precisa + $(stat -c %s "$f"))); done
livre=$(df -B1 --output=avail "$DESTINO" | tail -n1)
[ "$livre" -gt "$precisa" ] || { echo "ERRO: espaço insuficiente em $DESTINO." >&2; exit 1; }

# FAT/exFAT: sem dono nem permissões; datas com 2 s de precisão. --checksum compara o conteúdo: um arquivo
# danificado no cartão com o mesmo tamanho e a mesma data (exFAT com mapa de espaço estragado) é regravado.
RS=(rsync -rt --modify-window=2 --checksum)
mkdir -p "$DESTINO/ports/leitor-rsvp" "$DESTINO/books"
"${RS[@]}" --delete --exclude dados/ --exclude dicionarios/ --exclude dicionarios-LEIAME.txt \
    "$AQUI/app/" "$DESTINO/ports/leitor-rsvp/"
mkdir -p "$DESTINO/ports/leitor-rsvp/dicionarios"
"${RS[@]}" "$AQUI/app/dicionarios-LEIAME.txt" "$DESTINO/ports/leitor-rsvp/dicionarios/LEIAME.txt"
for f in "${DICS[@]}"; do
    echo "  dicionário: $(basename "$f")"
    "${RS[@]}" "$f" "$DESTINO/ports/leitor-rsvp/dicionarios/"
done
"${RS[@]}" "$AQUI/ports/Leitor RSVP.sh" "$DESTINO/ports/"
[ -e "$DESTINO/books/$EXEMPLO" ] || "${RS[@]}" "$AQUI/app/exemplo/$EXEMPLO" "$DESTINO/books/"
for f in "${ARQS[@]}"; do
    echo "  livro: $(basename "$f")"
    "${RS[@]}" "$f" "$DESTINO/books/"
done
sync

# Verificação byte a byte do que foi copiado.
erro=0
diff -rq --exclude=dados --exclude=dicionarios --exclude=dicionarios-LEIAME.txt "$AQUI/app" "$DESTINO/ports/leitor-rsvp" \
    || erro=1
for f in "${DICS[@]}"; do
    cmp -s "$f" "$DESTINO/ports/leitor-rsvp/dicionarios/$(basename "$f")" || { echo "difere: $(basename "$f")"; erro=1; }
done
cmp -s "$AQUI/ports/Leitor RSVP.sh" "$DESTINO/ports/Leitor RSVP.sh" || { echo "difere: Leitor RSVP.sh"; erro=1; }
for f in "${ARQS[@]}"; do
    cmp -s "$f" "$DESTINO/books/$(basename "$f")" || { echo "difere: $(basename "$f")"; erro=1; }
done
[ "$erro" = 0 ] || { echo "ERRO: a cópia não confere." >&2; exit 1; }
echo "INSTALADO_OK em $DESTINO: ports/leitor-rsvp, ports/Leitor RSVP.sh, ${#DICS[@]} arquivo(s) de dicionário e ${#ARQS[@]} livro(s) em books/."
