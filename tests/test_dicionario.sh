#!/usr/bin/env bash
# Testa tools/dicionario.py com os dicionários de exemplo em tests/fixtures/dict (formato DictFile do reader.dict).
set -euo pipefail
cd "$(dirname "$0")/.."
base="$(mktemp -d)"
trap 'rm -rf -- "${base:?}"' EXIT
falha() { echo "FALHA: $*" >&2; exit 1; }
TAB=$'\t'

saida="$(python3 tools/dicionario.py tests/fixtures/dict/mini-pt.df pt "$base")" || falha "conversão pt: $saida"
[ "$saida" = "pt: 7 verbetes, 10 chaves" ] || falha "resumo pt: $saida"
python3 tools/dicionario.py tests/fixtures/dict/mini-en.df en "$base" >/dev/null || falha "conversão en"
for f in pt.dat pt.idx pt.fold en.dat en.idx en.fold; do [ -f "$base/$f" ] || falha "faltou $f"; done

# índice: uma linha por chave, "foi" junta ir e ser, expressões e afixos ficam de fora
[ "$(grep -c '' "$base/pt.idx")" = 10 ] || falha "linhas do pt.idx: $(cat "$base/pt.idx")"
grep -q "^foi${TAB}[0-9]*,[0-9]*;[0-9]*,[0-9]*\$" "$base/pt.idx" || falha "foi sem dois pares: $(grep '^foi' "$base/pt.idx")"
! grep -q "^voltar" "$base/pt.idx" || falha "expressão no índice"
! grep -q "voltar a si" "$base/pt.dat" || falha "expressão no .dat"
! grep -q "ismo" "$base/pt.idx" || falha "sufixo no índice"
[ "$(LC_ALL=C sort "$base/pt.idx")" = "$(cat "$base/pt.idx")" ] || falha "pt.idx fora da ordem do sort C"
[ "$(LC_ALL=C sort "$base/en.idx")" = "$(cat "$base/en.idx")" ] || falha "en.idx fora da ordem do sort C"
[ "$(grep -c '' "$base/en.idx")" = 7 ] || falha "linhas do en.idx: $(cat "$base/en.idx")"
# ordem: o verbete maior primeiro ("ran" abre em "run"), com o exato valendo o triplo
run1="$(grep "^run${TAB}" "$base/en.idx" | cut -f2 | cut -d';' -f1)"
ran1="$(grep "^ran${TAB}" "$base/en.idx" | cut -f2 | cut -d';' -f1)"
[ "$ran1" = "$run1" ] || falha "ran devia abrir em run: $(grep "^ran${TAB}" "$base/en.idx")"
grep -q "^1\. A river that flows from Lake of the Woods, into Lake Winnipeg in; long\.\$" "$base/en.dat" \
    || falha "sobrou <>: $(grep 'river' "$base/en.dat")"

# chaves sem acento só no .fold, com o verbete acentuado
grep -q "^agua${TAB}" "$base/pt.fold" || falha "agua fora do .fold: $(cat "$base/pt.fold")"
! grep -q "^correr${TAB}" "$base/pt.fold" || falha "chave sem acento repetida no .fold"
[ "$(LC_ALL=C sort "$base/pt.fold")" = "$(cat "$base/pt.fold")" ] || falha "pt.fold fora da ordem do sort C"

# verbete de "água" pelo deslocamento do índice: texto limpo, classe, acepções numeradas
par="$(grep "^água${TAB}" "$base/pt.idx" | cut -f2)"
off="${par%,*}"; len="${par#*,}"
agua="$(tail -c +"$((off + 1))" "$base/pt.dat" | head -c "$len")"
[ "$(printf '%s\n' "$agua" | head -n1)" = "água" ] || falha "primeira linha: $agua"
printf '%s' "$agua" | grep -q "^~ PT: /ˈa.ɡwɐ/\$" || falha "pronúncia sem BR fica com o rótulo: $agua"
printf '%s' "$agua" | grep -q "^# Substantivo f\.\$" || falha "classe: $agua"
printf '%s' "$agua" | grep -q "^1\. (Química) líquido incolor, H2O, essencial à vida\$" || falha "acepção 1: $agua"
printf '%s' "$agua" | grep -q "^2\. chuva forte\$" || falha "acepção 2: $agua"
! printf '%s' "$agua" | grep -q '[<]\|&#' || falha "sobrou HTML: $agua"

# pronúncia: só a parte BR (pt) e US (en); subacepções a. e i.
grep -q "^~ /koˈʁe(ɾ)/\$" "$base/pt.dat" || falha "pronúncia BR"
grep -q "^~ /ɹʌn/\$" "$base/en.dat" || falha "pronúncia US"
grep -q "^1\. (intransitive) To move swiftly\.\$" "$base/en.dat" || falha "en 1."
grep -q "^   a\. To go at a fast pace\.\$" "$base/en.dat" || falha "en a."
grep -q "^      i\. Of a horse: to gallop\.\$" "$base/en.dat" || falha "en i."
grep -q "^2\. To flow\.\$" "$base/en.dat" || falha "en 2. depois da subacepção"
grep -q "^2\. An input device\.\$" "$base/en.dat" || falha "tabela não removida"
grep -q "^# Noun\$" "$base/en.dat" || falha "classe en"
echo "ok: dicionario"
