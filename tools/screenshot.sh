#!/usr/bin/env bash
# Captura uma tela do app no PC: tools/screenshot.sh <nome> "<ações>" [trecho do nome do livro]
# Usa o LÖVE de .ferramentas num X virtual (xvfb-run), com uma raiz temporária cuja pasta books
# aponta para os EPUBs da área de trabalho (ou LIVROS=dir). Grava shots/<nome>.png.
# LEITOR_DADOS=dir reaproveita configuração, progresso e cache entre capturas.
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/env.sh
nome="${1:?nome}"; acoes="${2:-}"; livro="${3:-}"
livros="${LIVROS:-$HOME/Desktop}"
raiz="$(mktemp -d)"; trap 'rm -rf "$raiz"' EXIT
mkdir -p "$raiz/books" shots
while IFS= read -r -d '' f; do ln -s "$f" "$raiz/books/$(basename "$f")"; done \
    < <(find "$livros" -maxdepth 1 -type f \( -iname '*.epub' -o -iname '*.rsvp' \) -print0)
[ -n "${EXTRA:-}" ] && cp "$EXTRA" "$raiz/books/"
dados="${LEITOR_DADOS:-$raiz/dados}"
args=()
if [ -n "$livro" ]; then
    alvo="$(find "$raiz/books" -maxdepth 1 -iname "*$livro*" | head -n1)"
    [ -n "$alvo" ] || { echo "livro não encontrado: $livro" >&2; exit 1; }
    args=("$alvo")
fi
inicio=$(date +%s.%N)
LEITOR_ROOT="$raiz" LEITOR_DADOS="$dados" LEITOR_SEM_REGISTRO=1 LEITOR_ACOES="$acoes" \
LEITOR_SCREENSHOT="$PWD/shots/$nome.png" \
    xvfb-run -a -s "-screen 0 640x480x24" "$_LR_ROOT/usr/bin/love-11.5" app "${args[@]}"
printf 'shots/%s.png (%.1f s)\n' "$nome" "$(echo "$(date +%s.%N) - $inicio" | bc)"
