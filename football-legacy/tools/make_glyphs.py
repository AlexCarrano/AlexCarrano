#!/usr/bin/env python3
"""Genera los atlas de dorsales y nombres de las camisetas.

Salida:
  assets/kits/digits.png   cifras 0-9 grandes (dorsal de la espalda y del pecho)
  assets/kits/letters.png  mayúsculas con acentos para el nombre de la espalda
  scripts/kit_glyphs.gd    métricas de cada glifo (se genera, no editar a mano)

Cada píxel guarda R = relleno, G = contorno (relleno engordado), A = contorno.
La fuente es Noto Sans (SIL Open Font License 1.1); los mapas de bits generados
pueden distribuirse con el juego.

Uso: python3 tools/make_glyphs.py [ruta/a/NotoSans-CondensedExtraBold.ttf]
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DEFAULT_FONT = "/usr/share/fonts/truetype/noto/NotoSans-CondensedExtraBold.ttf"

DIGITS = "0123456789"
LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZÁÉÍÓÚÀÈÌÒÙÄËÏÖÜÂÊÎÔÛÑÇÃÕØÆ'-. "


def build_atlas(font_path, chars, size, stroke, atlas_width):
    font = ImageFont.truetype(font_path, size)
    ascent, descent = font.getmetrics()
    cell_h = ascent + descent + 2 * stroke
    cells = {}
    x = y = 0
    placed = []
    for ch in chars:
        advance = font.getlength(ch)
        w = int(math.ceil(advance)) + 2 * stroke
        if x + w > atlas_width:
            x = 0
            y += cell_h + 2
        placed.append((ch, x, y, w))
        cells[ch] = [x, y, w, cell_h, round(advance, 2)]
        x += w + 2
    height = y + cell_h
    fill = Image.new("L", (atlas_width, height), 0)
    outline = Image.new("L", (atlas_width, height), 0)
    df = ImageDraw.Draw(fill)
    do = ImageDraw.Draw(outline)
    for ch, cx, cy, w in placed:
        if ch == " ":
            continue
        origin = (cx + stroke, cy + stroke)
        df.text(origin, ch, font=font, fill=255, anchor="la")
        do.text(origin, ch, font=font, fill=255, anchor="la", stroke_width=stroke, stroke_fill=255)
    zero = Image.new("L", (atlas_width, height), 0)
    atlas = Image.merge("RGBA", (fill, outline, zero, outline))
    # Altura de las mayúsculas, para encajar el texto por la parte visible.
    cap_box = font.getbbox("H", anchor="la")
    meta = {"ascent": ascent, "descent": descent, "stroke": stroke, "cap_top": cap_box[1] + stroke, "cap_bottom": cap_box[3] + stroke,
            "cells": cells}
    return atlas, meta


def gd_value(v, indent=0):
    pad = "\t" * indent
    if isinstance(v, dict):
        items = []
        for k, val in v.items():
            items.append("%s\t%s: %s," % (pad, gd_string(k), gd_value(val, indent + 1)))
        return "{\n" + "\n".join(items) + "\n" + pad + "}"
    if isinstance(v, list):
        return "[" + ", ".join(gd_value(i) for i in v) + "]"
    if isinstance(v, str):
        return gd_string(v)
    return repr(v)


def gd_string(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    font_path = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_FONT
    out_dir = os.path.join(ROOT, "assets", "kits")
    os.makedirs(out_dir, exist_ok=True)
    digits, dmeta = build_atlas(font_path, DIGITS, 240, 9, 1024)
    letters, lmeta = build_atlas(font_path, LETTERS, 96, 4, 1024)
    digits.save(os.path.join(out_dir, "digits.png"), optimize=True)
    letters.save(os.path.join(out_dir, "letters.png"), optimize=True)
    dmeta["atlas"] = "res://assets/kits/digits.png"
    lmeta["atlas"] = "res://assets/kits/letters.png"
    script = [
        "class_name KitGlyphs",
        "",
        "# Generado por tools/make_glyphs.py a partir de Noto Sans (SIL Open Font License 1.1).",
        "# No editar a mano: vuelve a ejecutar el script si cambian la fuente o los caracteres.",
        "# cells: carácter -> [x, y, ancho, alto, avance] en píxeles del atlas.",
        "",
        "const DIGITS := " + gd_value(dmeta),
        "",
        "const LETTERS := " + gd_value(lmeta),
        "",
    ]
    with open(os.path.join(ROOT, "scripts", "kit_glyphs.gd"), "w", encoding="utf-8") as f:
        f.write("\n".join(script))
    print("digits", digits.size, "letters", letters.size)


if __name__ == "__main__":
    main()
