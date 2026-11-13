#!/usr/bin/env python3
"""Gera a arte do sistema "Livros" para o tema do EmulationStation (estilo Epic Noir).

  _art/posters/books.jpg      580x540: fundo escuro, a palavra "Livros" no estilo RSVP
  _art/controllers/books.png  530x400: livro aberto com a palavra em destaque (fundo transparente)

Uso: python3 -I tools/poster.py app/tema-es app/fonts/atkinson-hyperlegible/AtkinsonHyperlegible-Regular.ttf
"""
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

FOCUS = (255, 80, 0)
WORD_COLOR = (236, 236, 236)
GUIDE = (110, 110, 110)


def rsvp_word(draw, font, word, focus_index, anchor_x, baseline_y, guides=True):
    """Desenha `word` com a letra `focus_index` em laranja, alinhada no x `anchor_x`."""
    before = word[:focus_index]
    focus = word[focus_index]
    w_before = draw.textlength(before, font=font)
    w_focus = draw.textlength(focus, font=font)
    x = anchor_x - w_before - w_focus / 2
    ascent, descent = font.getmetrics()
    top = baseline_y - ascent
    draw.text((x, top), before, font=font, fill=WORD_COLOR)
    draw.text((x + w_before, top), focus, font=font, fill=FOCUS)
    draw.text((x + w_before + w_focus, top), word[focus_index + 1:], font=font, fill=WORD_COLOR)
    if guides:
        cap_top = baseline_y - int(ascent * 0.78)
        gap = int(ascent * 0.32)
        draw.line([(anchor_x, cap_top - gap - 26), (anchor_x, cap_top - gap)], fill=GUIDE, width=3)
        draw.line([(anchor_x, baseline_y + descent // 2 + gap), (anchor_x, baseline_y + descent // 2 + gap + 26)],
                  fill=GUIDE, width=3)


def poster(out, font_path):
    w, h = 580, 540
    img = Image.new("RGB", (w, h), (0, 0, 0))
    px = img.load()
    for y in range(h):
        for x in range(w):
            t = min(1.0, (x * 0.8 + y * 0.35) / (w * 0.95))
            v = int(4 + 40 * t)
            px[x, y] = (v, v, v)
    draw = ImageDraw.Draw(img)
    # faixas diagonais discretas, como no Epic Noir
    for k in range(-3, 6):
        off = k * 150
        draw.line([(off, 0), (off + h * 1.05, h)], fill=(18, 18, 18), width=3)
        draw.line([(off + 420, 0), (off - 130, h)], fill=(16, 16, 16), width=3)
    font = ImageFont.truetype(font_path, 118)
    rsvp_word(draw, font, "Livros", 2, int(w * 0.5), int(h * 0.55))
    small = ImageFont.truetype(font_path, 26)
    label = "uma palavra por vez"
    draw.text(((w - draw.textlength(label, font=small)) / 2, int(h * 0.72)), label, font=small, fill=(150, 150, 150))
    img.save(out + "/_art/posters/books.jpg", quality=92)


def controller(out, font_path):
    w, h = 530, 400
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.ellipse([70, 300, 460, 350], fill=(0, 0, 0, 150))
    img = Image.alpha_composite(img, shadow.filter(ImageFilter.GaussianBlur(10)))
    d = ImageDraw.Draw(img)
    cx = w // 2
    # capa e páginas do livro aberto
    d.polygon([(40, 120), (cx, 150), (w - 40, 120), (w - 30, 318), (cx, 340), (30, 318)], fill=(28, 28, 28))
    d.polygon([(52, 112), (cx - 4, 140), (cx - 4, 326), (46, 300)], fill=(214, 214, 210))
    d.polygon([(w - 52, 112), (cx + 4, 140), (cx + 4, 326), (w - 46, 300)], fill=(226, 226, 222))
    d.line([(cx, 140), (cx, 328)], fill=(150, 150, 146), width=3)
    for i in range(9):
        y0 = 150 + i * 17
        d.line([(76, y0 - 18 + i * 0.4), (cx - 24, y0 + 6)], fill=(170, 170, 166), width=3)
        d.line([(cx + 24, y0 + 6), (w - 76, y0 - 18 + i * 0.4)], fill=(176, 176, 172), width=3)
    # visor RSVP por cima
    d.rounded_rectangle([cx - 165, 30, cx + 165, 118], radius=16, fill=(12, 12, 12), outline=(70, 70, 70), width=3)
    font = ImageFont.truetype(font_path, 52)
    rsvp_word(d, font, "leitura", 2, cx - 20, 88, guides=False)
    d.line([(cx - 20, 36), (cx - 20, 44)], fill=GUIDE, width=3)
    d.line([(cx - 20, 104), (cx - 20, 112)], fill=GUIDE, width=3)
    img.save(out + "/_art/controllers/books.png")


def main():
    out, font_path = sys.argv[1], sys.argv[2]
    import os
    os.makedirs(out + "/_art/posters", exist_ok=True)
    os.makedirs(out + "/_art/controllers", exist_ok=True)
    poster(out, font_path)
    controller(out, font_path)


if __name__ == "__main__":
    main()
