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

# 5) diagnóstico de reinícios: log anterior guardado, status anotado, dmesg e pstore uma vez por boot
dados="$raiz/ports/leitor-rsvp/dados"
rm -rf "$dados"
cat > "$bin/dmesg" <<'FIM'
#!/usr/bin/env bash
echo "rk817: ON source 0x80 OFF source 0x04"
FIM
cat > "$base/love-fala" <<'FIM'
#!/usr/bin/env bash
echo "[leitor] sessão $SESSAO"
exit "${LOVE_STATUS:-0}"
FIM
chmod +x "$bin/dmesg" "$base/love-fala"
mkdir -p "$base/pstore"
echo "Kernel panic - teste" > "$base/pstore/console-ramoops-0"
echo "aaaaaaaa-1111-2222-3333-444444444444" > "$base/boot_id"
sessao() {
    PATH="$bin:$PATH" LEITOR_LOVE="$base/love-fala" LEITOR_BOOT_ID="$base/boot_id" LEITOR_PSTORE="$base/pstore" \
        SESSAO="$1" LOVE_STATUS="${2:-0}" LOG_OUT=/dev/null bash "$raiz/ports/leitor-rsvp/abrir.sh" || true
}
sessao 1 137
grep -q "sessão 1" "$dados/log.txt" || falha "log da sessão 1: $(cat "$dados/log.txt")"
grep -q "LÖVE saiu com status 137" "$dados/log.txt" || falha "status não anotado: $(cat "$dados/log.txt")"
grep -q "rk817: ON source" "$dados/log.txt" || falha "saída anormal sem o fim do dmesg"
boots=("$dados"/diag/boot-*-aaaaaaaa)
[ "${#boots[@]}" = 1 ] && [ -d "${boots[0]}" ] || falha "pasta do boot: ${boots[*]}"
grep -q "rk817" "${boots[0]}/dmesg.txt" || falha "dmesg do boot"
grep -q "Kernel panic" "${boots[0]}/pstore/console-ramoops-0" || falha "pstore do boot"
sessao 2
grep -q "sessão 1" "$dados/diag/log-1.txt" || falha "log anterior não guardado"
grep -q "sessão 2" "$dados/log.txt" || falha "log da sessão 2"
grep -q "status 0" "$dados/log.txt" || falha "status 0 não anotado"
grep -q "rk817" "$dados/log.txt" && falha "saída normal não precisa do dmesg"
[ "$(ls -d "$dados"/diag/boot-* | wc -l)" = 1 ] || falha "mesmo boot gravou de novo"
for n in 3 4 5 6 7 8; do sessao "$n"; done
[ "$(ls "$dados"/diag/log-*.txt | wc -l)" = 5 ] || falha "guarda só 5 logs antigos: $(ls "$dados/diag")"
grep -q "sessão 7" "$dados/diag/log-1.txt" || falha "log-1 é o mais recente"
grep -q "sessão 3" "$dados/diag/log-5.txt" || falha "log-5 é o mais antigo"
# boot novo sem pstore: pasta nova, sem a subpasta pstore
echo "bbbbbbbb-1111" > "$base/boot_id"
rm -f "$base/pstore/"*
sessao 9
novo=("$dados"/diag/boot-*-bbbbbbbb)
[ -d "${novo[0]}" ] || falha "boot novo sem pasta"
[ -e "${novo[0]}/pstore" ] && falha "pstore vazio não precisa de pasta"
# só os 10 boots mais recentes
for n in 01 02 03 04 05 06 07 08 09 10 11; do mkdir -p "$dados/diag/boot-20200101-0000$n-velho$n"; done
echo "cccccccc-1111" > "$base/boot_id"
sessao 10
[ "$(ls -d "$dados"/diag/boot-* | wc -l)" = 10 ] || falha "mais de 10 boots: $(ls "$dados/diag")"
[ -d "$dados/diag/boot-20200101-000001-velho01" ] && falha "boot mais velho não foi apagado"
ls -d "$dados"/diag/boot-*-cccccccc >/dev/null || falha "boot atual apagado"

echo "lançador ok"
