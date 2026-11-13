#!/usr/bin/env python3
"""Gera app/lib/unicode_data.lua com as propriedades Unicode que o RSVP Nano consulta na HarfBuzz.

O Nano classifica caracteres com hb_unicode_general_category e hb_unicode_script. Este gerador
consulta as mesmas funções na libharfbuzz do sistema (via ctypes) para todo o espaço de codepoints.

Saída: return { cat = {ini, fim, código, ...}, cjk = {ini, fim, ...} }
  cat: 1=Lu 2=Ll 3=Lt 4=Lm 5=Lo 6=Nd 7=Zs/Zl/Zp (as demais categorias ficam fora)
  cjk: faixas cujo script é Han, Hiragana ou Katakana (UnicodeText::isCjkScript)
Uso: python3 -I tools/gen_unicode.py > app/lib/unicode_data.lua
"""
import ctypes
import ctypes.util

hb = ctypes.CDLL(ctypes.util.find_library("harfbuzz") or "libharfbuzz.so.0")
hb.hb_unicode_funcs_get_default.restype = ctypes.c_void_p
hb.hb_unicode_general_category.argtypes = [ctypes.c_void_p, ctypes.c_uint32]
hb.hb_unicode_general_category.restype = ctypes.c_int
hb.hb_unicode_script.argtypes = [ctypes.c_void_p, ctypes.c_uint32]
hb.hb_unicode_script.restype = ctypes.c_uint32
hb.hb_version_string.restype = ctypes.c_char_p
FUNCS = hb.hb_unicode_funcs_get_default()

# hb_unicode_general_category_t
HB_CODES = {9: 1, 5: 2, 8: 3, 6: 4, 7: 5, 13: 6, 27: 7, 28: 7, 29: 7}


def tag(s):
    return (ord(s[0]) << 24) | (ord(s[1]) << 16) | (ord(s[2]) << 8) | ord(s[3])


CJK_SCRIPTS = {tag("Hani"), tag("Hira"), tag("Kana")}


def runs(values):
    out, start, current = [], 0, 0
    for cp, value in enumerate(values):
        if value != current:
            if current:
                out.append((start, cp - 1, current))
            start, current = cp, value
    if current:
        out.append((start, len(values) - 1, current))
    return out


def emit(name, items, width):
    print("  %s = {" % name)
    for i in range(0, len(items), width):
        print("    " + ",".join(items[i:i + width]) + ",")
    print("  },")


def main():
    cats, cjk = [], []
    for cp in range(0x110000):
        if 0xD800 <= cp <= 0xDFFF:
            cats.append(0)
            cjk.append(0)
            continue
        cats.append(HB_CODES.get(hb.hb_unicode_general_category(FUNCS, cp), 0))
        cjk.append(1 if hb.hb_unicode_script(FUNCS, cp) in CJK_SCRIPTS else 0)

    print("-- Gerado por tools/gen_unicode.py a partir da HarfBuzz %s. Não editar à mão."
          % hb.hb_version_string().decode())
    print("-- cat: {início, fim, código} 1=Lu 2=Ll 3=Lt 4=Lm 5=Lo 6=Nd 7=Z*; cjk: {início, fim}")
    print("return {")
    emit("cat", ["%d,%d,%d" % r for r in runs(cats)], 10)
    emit("cjk", ["%d,%d" % (a, b) for a, b, _ in runs(cjk)], 12)
    print("}")


if __name__ == "__main__":
    main()
