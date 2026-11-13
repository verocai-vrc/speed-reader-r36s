# Fonte: source tools/env.sh — coloca luajit e love (extraídos em .ferramentas) no PATH, sem instalar no sistema.
_LR_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.ferramentas/root"
export PATH="$_LR_ROOT/usr/bin:$PATH"
love() { "$_LR_ROOT/usr/bin/love-11.5" "$@"; }
export -f love 2>/dev/null || true
export LD_LIBRARY_PATH="$_LR_ROOT/usr/lib/x86_64-linux-gnu:${LD_LIBRARY_PATH:-}"
export ALSOFT_CONF="$_LR_ROOT/etc/openal/alsoft.conf"
