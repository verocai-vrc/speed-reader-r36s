#!/usr/bin/env bash
# Recria os EPUBs de teste a partir das pastas *-src (mimetype primeiro e sem compressão).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../tests/fixtures"
for src in epub3-src:mini.epub epub2-src:epub2.epub drm-src:drm.epub calibre-src:calibre.epub escaneado-src:escaneado.epub paginas3-src:paginas3.epub notas-src:notas.epub; do
    dir="${src%%:*}" out="${src##*:}"
    rm -f "$out"
    (cd "$dir" && zip -X -0 -q "../$out" mimetype && zip -X -9 -r -q "../$out" . -x mimetype)
done
echo "fixtures ok"
