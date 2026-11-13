#!/usr/bin/env python3
"""Gera app/lib/unicode_data.lua: categorias gerais Unicode (BMP) em faixas.

O RSVP Nano usa as categorias do HarfBuzz; aqui elas vêm do unicodedata do Python.
Códigos: 1=Lu 2=Ll 3=Lt 4=Lm 5=Lo 6=Nd 7=Zs/Zl/Zp. Qualquer outra categoria fica fora da tabela.
Uso: python3 tools/gen_unicode.py > app/lib/unicode_data.lua
"""
import unicodedata

CODES = {"Lu": 1, "Ll": 2, "Lt": 3, "Lm": 4, "Lo": 5, "Nd": 6, "Zs": 7, "Zl": 7, "Zp": 7}


def main():
    runs = []
    start, current = None, 0
    for cp in range(0x10000):
        code = CODES.get(unicodedata.category(chr(cp)), 0)
        if code != current:
            if current:
                runs.append((start, cp - 1, current))
            start, current = cp, code
    if current:
        runs.append((start, 0xFFFF, current))

    print("-- Gerado por tools/gen_unicode.py (Unicode %s). Não editar à mão." % unicodedata.unidata_version)
    print("-- Faixas {início, fim, código}: 1=Lu 2=Ll 3=Lt 4=Lm 5=Lo 6=Nd 7=Z*")
    print("return {")
    line = []
    for a, b, c in runs:
        line.append("%d,%d,%d" % (a, b, c))
        if len(line) == 12:
            print("  " + ",".join(line) + ",")
            line = []
    if line:
        print("  " + ",".join(line) + ",")
    print("}")


if __name__ == "__main__":
    main()
