#!/usr/bin/env bash
# Compila o gabarito com o código do próprio RSVP Nano e grava parity/expected.tsv.
# A HarfBuzz e a SheenBidi vêm de rsvpnano/lib, com as mesmas flags do firmware.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NANO="${NANO:-/home/arthur/Documents/esp32 rsvp nano/rsvpnano}"
OUT="${PARITY_BUILD:-$HERE/.build}"
mkdir -p "$OUT"

HB="$NANO/lib/HarfBuzz/upstream/src"
SB="$NANO/lib/SheenBidi/upstream"

if [ ! -f "$OUT/harfbuzz.o" ]; then
    g++ -std=gnu++17 -O1 -DHB_TINY -c "$HB/harfbuzz.cc" -o "$OUT/harfbuzz.o"
fi
if [ ! -f "$OUT/sheenbidi.a" ]; then
    rm -rf "$OUT/sb" && mkdir -p "$OUT/sb"
    while IFS= read -r -d '' f; do
        gcc -std=c11 -O1 -DSB_CONFIG_DISABLE_SCRATCH_MEMORY -I"$SB/Headers" -I"$SB/Source" \
            -c "$f" -o "$OUT/sb/$(basename "${f%.c}").o"
    done < <(find "$SB/Source" -name '*.c' -print0)
    ar rcs "$OUT/sheenbidi.a" "$OUT"/sb/*.o
fi

g++ -std=gnu++23 -O1 -I"$NANO/test/support" -I"$NANO/src" -I"$HB" -I"$SB/Headers" \
    "$HERE/harness.cpp" "$NANO/src/reader/ReadingLoop.cpp" "$NANO/src/text/RsvpTokenizer.cpp" \
    "$NANO/src/text/TextNormalizer.cpp" "$OUT/harfbuzz.o" "$OUT/sheenbidi.a" -o "$OUT/harness"

"$OUT/harness" "$HERE/corpus.txt" > "$HERE/expected.tsv"
echo "expected.tsv: $(wc -l < "$HERE/expected.tsv") linhas"
