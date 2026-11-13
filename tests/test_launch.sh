#!/usr/bin/env bash
# Testa o lançador: abrir.sh tem que passar ao LÖVE exatamente a pasta do app e o caminho do livro,
# mesmo com espaços, parênteses e apóstrofo no nome. Usa um "love" falso que grava os argumentos.
set -euo pipefail
cd "$(dirname "$0")/.."
base="$(mktemp -d)"
trap 'rm -rf -- "${base:?}"' EXIT
raiz="$base/roms"
mkdir -p "$raiz/ports" "$raiz/books"
cp -r app "$raiz/ports/leitor-rsvp"
cp "ports/Leitor RSVP.sh" "$raiz/ports/"
livro="$raiz/books/O Mito (de) Sisifo - d'Camus.epub"
: > "$livro"
cat > "$base/love-falso" <<'FIM'
#!/usr/bin/env bash
: > "$ARGS_OUT"
for a in "$@"; do printf '%s\n' "$a" >> "$ARGS_OUT"; done
FIM
chmod +x "$base/love-falso"

falha() { echo "FALHA: $*" >&2; exit 1; }

# 1) chamado pelo ES com o livro
ARGS_OUT="$base/args1" LEITOR_LOVE="$base/love-falso" bash "$raiz/ports/leitor-rsvp/abrir.sh" "$livro"
esperado="$(printf '%s\n%s\n' "$raiz/ports/leitor-rsvp" "$livro")"
[ "$(cat "$base/args1")" = "$esperado" ] || falha "argumentos com livro: $(cat "$base/args1")"
[ -f "$raiz/ports/leitor-rsvp/dados/log.txt" ] || falha "sem dados/log.txt"

# 2) pelo atalho em Ports, sem livro
ARGS_OUT="$base/args2" LEITOR_LOVE="$base/love-falso" bash "$raiz/ports/Leitor RSVP.sh"
[ "$(cat "$base/args2")" = "$raiz/ports/leitor-rsvp" ] || falha "argumentos sem livro: $(cat "$base/args2")"

# 3) sem LÖVE: sai com 1
if LEITOR_LOVE="$base/nao-existe" PATH="/usr/bin:/bin" bash "$raiz/ports/leitor-rsvp/abrir.sh" 2>/dev/null; then
    falha "devia falhar sem LÖVE"
fi

echo "lançador ok"
