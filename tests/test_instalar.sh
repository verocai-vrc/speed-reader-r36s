#!/usr/bin/env bash
# Testa a conversão do instalador: com o ebook-convert (Calibre) no PATH, MOBI/AZW3/FB2/DOCX viram EPUB em books/;
# sem ele, aviso e esses arquivos ficam de fora. Usa --destino temporário e um ebook-convert falso.
set -euo pipefail
cd "$(dirname "$0")/.."
base="$(mktemp -d)"
trap 'rm -rf -- "${base:?}"' EXIT
falha() { echo "FALHA: $*" >&2; exit 1; }
# os dicionários de verdade (.dicionarios, ~130 MB) ficam de fora; o caso 5 usa uns falsos
export LEITOR_DICIONARIOS_DIR="$base/sem-dicionarios"

src="$base/livros"
mkdir -p "$src" "$base/bin"
echo "mobi" > "$src/Um Livro (2).mobi"
echo "fb2" > "$src/outro.FB2"
echo "docx" > "$src/texto.docx"
echo "epub de verdade" > "$src/normal.epub"
echo "mobi do mesmo livro" > "$src/normal.mobi" # o EPUB que já existe ganha
echo "não é livro" > "$src/foto.jpg"
cat > "$base/bin/ebook-convert" <<'FIM'
#!/usr/bin/env bash
# ebook-convert ENTRADA SAIDA.epub
[ "${2##*.}" = epub ] || exit 1
echo "epub convertido de $(basename "$1")" > "$2"
FIM
chmod +x "$base/bin/ebook-convert"

# 1) com o Calibre: os três convertidos, o EPUB copiado como está, o resto fora
d1="$base/d1"
saida="$(PATH="$base/bin:$PATH" bash instalar-no-cartao.sh --destino "$d1" --livros "$src" 2>&1)" || falha "instalador: $saida"
for n in "Um Livro (2).epub" outro.epub texto.epub normal.epub; do
    [ -f "$d1/books/$n" ] || falha "faltou books/$n: $(ls "$d1/books")"
done
grep -q "convertido de Um Livro (2).mobi" "$d1/books/Um Livro (2).epub" || falha "conteúdo do EPUB convertido"
[ "$(cat "$d1/books/normal.epub")" = "epub de verdade" ] || falha "EPUB original mudou"
ls "$d1/books" | grep -qiE '\.(mobi|fb2|docx|jpg)$' && falha "copiou o original: $(ls "$d1/books")"
echo "$saida" | grep -q "INSTALADO_OK" || falha "sem INSTALADO_OK: $saida"

# 2) de novo no mesmo destino: o EPUB já convertido não é refeito (o progresso depende do tamanho do arquivo)
echo "mudou" > "$d1/books/outro.epub"
PATH="$base/bin:$PATH" bash instalar-no-cartao.sh --destino "$d1" --livros "$src" >/dev/null 2>&1 || falha "segunda instalação"
[ "$(cat "$d1/books/outro.epub")" = "mudou" ] || falha "reconverteu um livro que já estava no cartão"

# 3) sem o Calibre: aviso, e só o EPUB vai
d2="$base/d2"
saida="$(LEITOR_EBOOK_CONVERT="$base/nao-existe" bash instalar-no-cartao.sh --destino "$d2" --livros "$src" 2>&1)" \
    || falha "instalador sem Calibre: $saida"
echo "$saida" | grep -q "Instale o Calibre para converter MOBI/AZW3/FB2/DOCX" || falha "sem aviso: $saida"
[ -f "$d2/books/normal.epub" ] || falha "faltou o EPUB sem Calibre"
ls "$d2/books" | grep -qiE '\.(mobi|fb2|docx)$|Um Livro|texto|outro' && falha "copiou o que não converteu: $(ls "$d2/books")"

# 4) arquivo único passado direto também é convertido
d3="$base/d3"
PATH="$base/bin:$PATH" bash instalar-no-cartao.sh --destino "$d3" --livros "$src/texto.docx" >/dev/null 2>&1 || falha "arquivo único"
[ -f "$d3/books/texto.epub" ] || falha "arquivo único não convertido: $(ls "$d3/books")"

# 5) dicionários: copiados com o LEIAME; instalar de novo sem eles não apaga a pasta; sem eles, aviso
dic="$base/dic"
mkdir -p "$dic"
for f in pt.idx pt.fold pt.dat; do echo "falso $f" > "$dic/$f"; done
echo "não vai" > "$dic/notas.txt"
d4="$base/d4"
saida="$(bash instalar-no-cartao.sh --destino "$d4" --dicionarios "$dic" 2>&1)" || falha "com dicionários: $saida"
for f in pt.idx pt.fold pt.dat LEIAME.txt; do
    [ -f "$d4/ports/leitor-rsvp/dicionarios/$f" ] || falha "faltou dicionarios/$f: $(ls "$d4/ports/leitor-rsvp/dicionarios")"
done
cmp -s "$dic/pt.dat" "$d4/ports/leitor-rsvp/dicionarios/pt.dat" || falha "pt.dat difere"
[ -e "$d4/ports/leitor-rsvp/dicionarios/notas.txt" ] && falha "copiou o que não é dicionário"
[ -e "$d4/ports/leitor-rsvp/dicionarios-LEIAME.txt" ] && falha "LEIAME fora da pasta dos dicionários"
echo "$saida" | grep -q "Sem dicionários" && falha "aviso com dicionários: $saida"
echo "$saida" | grep -q "INSTALADO_OK" || falha "sem INSTALADO_OK com dicionários: $saida"
saida="$(bash instalar-no-cartao.sh --destino "$d4" 2>&1)" || falha "reinstalação sem dicionários: $saida"
[ -f "$d4/ports/leitor-rsvp/dicionarios/pt.idx" ] || falha "reinstalação apagou os dicionários"
echo "$saida" | grep -q "Sem dicionários (rode tools/dicionario.py; veja o README)." || falha "sem aviso: $saida"
echo "$saida" | grep -q "INSTALADO_OK" || falha "a verificação falhou com os dicionários antigos: $saida"

# 6) arquivo danificado no cartão com o mesmo tamanho e a mesma data (exFAT que grava um arquivo por cima de outro):
#    reinstalar compara o conteúdo e regrava
alvo="$d4/ports/leitor-rsvp/lib/power.lua"
dano="$d4/ports/leitor-rsvp/dicionarios/pt.dat"
for f in "$alvo" "$dano"; do
    tam=$(stat -c %s "$f"); cp -p "$f" "$base/ref"
    head -c "$tam" /dev/zero | tr '\0' 'x' > "$f"; touch -r "$base/ref" "$f"
done
saida="$(bash instalar-no-cartao.sh --destino "$d4" --dicionarios "$dic" 2>&1)" || falha "reinstalação com arquivo danificado: $saida"
cmp -s app/lib/power.lua "$alvo" || falha "power.lua danificado não foi regravado"
cmp -s "$dic/pt.dat" "$dano" || falha "pt.dat danificado não foi regravado"

echo "instalador ok"
