#!/usr/bin/env python3
"""PNG de cor sólida, só com a biblioteca padrão. Uso: python3 -I tools/gen_png.py SAÍDA LARGURA ALTURA [R G B]"""
import struct
import sys
import zlib


def chunk(kind, data):
    body = kind + data
    return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)


def main():
    out, w, h = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    rgb = bytes(int(v) for v in sys.argv[4:7]) if len(sys.argv) >= 7 else bytes((90, 120, 160))
    row = b"\0" + rgb * w
    data = zlib.compress(row * h, 9)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", data) + chunk(b"IEND", b"")
    with open(out, "wb") as f:
        f.write(png)


if __name__ == "__main__":
    main()
