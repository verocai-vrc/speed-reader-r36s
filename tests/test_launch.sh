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

# 4) suspensão automática do ArkOS: parada enquanto o LÖVE roda e religada depois, mesmo se ele falhar
bin="$base/bin"
mkdir -p "$bin"
cat > "$bin/systemctl" <<'FIM'
#!/usr/bin/env bash
if [ "$1" = "is-active" ]; then [ "${AUTOSUSP_ATIVO:-1}" = 1 ]; exit $?; fi
if [ "$1" = "is-enabled" ]; then [ "${AUTOSUSP_HABILITADO:-1}" = 1 ]; exit $?; fi
echo "systemctl $*" >> "$LOG_OUT"
FIM
cat > "$bin/sudo" <<'FIM'
#!/usr/bin/env bash
[ "$1" = "-n" ] && shift
exec "$@"
FIM
cat > "$base/love-anota" <<'FIM'
#!/usr/bin/env bash
echo "love" >> "$LOG_OUT"
exit "${LOVE_STATUS:-0}"
FIM
chmod +x "$bin/systemctl" "$bin/sudo" "$base/love-anota"
abrir() { PATH="$bin:$PATH" LEITOR_LOVE="$base/love-anota" bash "$raiz/ports/leitor-rsvp/abrir.sh"; }
esperado="$(printf 'systemctl stop autosuspend\nlove\nsystemctl start autosuspend')"
LOG_OUT="$base/log4" abrir
[ "$(cat "$base/log4")" = "$esperado" ] || falha "autosuspend: $(cat "$base/log4")"
set +e
LOG_OUT="$base/log5" LOVE_STATUS=3 abrir
st=$?
set -e
[ "$st" = 3 ] || falha "status do LÖVE perdido: $st"
[ "$(cat "$base/log5")" = "$esperado" ] || falha "autosuspend com erro: $(cat "$base/log5")"
LOG_OUT="$base/log6" AUTOSUSP_ATIVO=0 AUTOSUSP_HABILITADO=0 abrir
[ "$(cat "$base/log6")" = "love" ] || falha "autosuspend desligado no sistema: $(cat "$base/log6")"
# no boot (gancho do ES) a suspensão pode estar habilitada mas ainda na fila para começar: parar cancela a partida
LOG_OUT="$base/log7" AUTOSUSP_ATIVO=0 abrir
esperado7="$(printf 'systemctl stop --no-block autosuspend\nlove\nsystemctl start autosuspend')"
[ "$(cat "$base/log7")" = "$esperado7" ] || falha "autosuspend ainda começando: $(cat "$base/log7")"

echo "lançador ok"
