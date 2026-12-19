#!/usr/bin/env python3
"""Genera el atlas de anuncios de las vallas del estadio.

Salida: assets/stadium/ads.png, 1024 x 1024: ocho anuncios de 1024 x 128 apilados en
vertical. El 0 es la animación de gol (las vallas LED lo muestran tras un gol); el resto
rota durante el partido. Todas las marcas son inventadas para el juego.

La fuente es Noto Sans (SIL Open Font License 1.1); el mapa de bits generado puede
distribuirse con el juego.

Uso: python3 tools/make_ads.py [carpeta/de/fuentes/noto]
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
FONT_DIR = sys.argv[1] if len(sys.argv) > 1 else "/usr/share/fonts/truetype/noto"
W, H = 1024, 128

# texto, fondo, fondo 2 (degradado), color del texto, icono, fuente
ADS = [
    ("¡GOL!", (200, 20, 30), (255, 120, 0), (255, 236, 60), "goal", "NotoSans-Black.ttf"),
    ("FOOTBALL LEGACY 3D", (8, 18, 52), (20, 52, 120), (255, 255, 255), "ball", "NotoSans-CondensedBlack.ttf"),
    ("CAFÉ DEL PUERTO", (70, 36, 20), (120, 66, 34), (250, 232, 200), "cup", "NotoSans-CondensedExtraBold.ttf"),
    ("AGUA CUMBRE", (0, 120, 200), (70, 190, 240), (255, 255, 255), "peak", "NotoSans-Black.ttf"),
    ("SEGUROS FARO", (255, 200, 0), (255, 230, 80), (16, 30, 80), "lighthouse", "NotoSans-CondensedBlack.ttf"),
    ("NUBE MÓVIL", (90, 30, 150), (160, 70, 220), (255, 255, 255), "cloud", "NotoSans-Black.ttf"),
    ("RUTA NEUMÁTICOS", (12, 12, 12), (40, 40, 44), (255, 210, 0), "tyre", "NotoSans-CondensedBlack.ttf"),
    ("RESPETO · JUEGO LIMPIO", (0, 110, 60), (20, 160, 90), (255, 255, 255), "hands", "NotoSans-CondensedExtraBold.ttf"),
]


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def background(draw, c0, c1, kind):
    for x in range(W):
        t = 0.5 - 0.5 * math.cos(x / W * math.pi * 2.0)
        draw.line([(x, 0), (x, H)], fill=lerp(c0, c1, t))
    if kind == "goal":
        # Franjas diagonales que dan sensación de movimiento.
        for i in range(-4, 40):
            x0 = i * 48
            draw.polygon([(x0, H), (x0 + 22, H), (x0 + 22 + H * 0.6, 0), (x0 + H * 0.6, 0)], fill=lerp(c0, c1, 0.35))


def icon(draw, kind, cx, cy, size, color, back):
    r = size / 2
    if kind == "ball":
        draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=color)
        for a in range(5):
            ang = a / 5 * math.tau - math.pi / 2
            px, py = cx + math.cos(ang) * r * 0.62, cy + math.sin(ang) * r * 0.62
            pts = [(px + math.cos(ang + k / 5 * math.tau) * r * 0.22, py + math.sin(ang + k / 5 * math.tau) * r * 0.22) for k in range(5)]
            draw.polygon(pts, fill=back)
        pts = [(cx + math.cos(k / 5 * math.tau - math.pi / 2) * r * 0.3, cy + math.sin(k / 5 * math.tau - math.pi / 2) * r * 0.3) for k in range(5)]
        draw.polygon(pts, fill=back)
    elif kind == "cup":
        draw.rounded_rectangle([cx - r * 0.7, cy - r * 0.35, cx + r * 0.45, cy + r * 0.75], radius=r * 0.2, fill=color)
        draw.arc([cx + r * 0.2, cy - r * 0.15, cx + r * 0.85, cy + r * 0.45], -90, 90, fill=color, width=int(r * 0.16))
        for k in range(3):
            x = cx - r * 0.45 + k * r * 0.35
            draw.arc([x - r * 0.12, cy - r * 1.0, x + r * 0.12, cy - r * 0.45], 90, 270, fill=color, width=int(r * 0.09))
    elif kind == "peak":
        draw.polygon([(cx - r, cy + r * 0.7), (cx - r * 0.1, cy - r * 0.8), (cx + r, cy + r * 0.7)], fill=color)
        draw.polygon([(cx - r * 0.38, cy - r * 0.15), (cx - r * 0.1, cy - r * 0.8), (cx + r * 0.2, cy - r * 0.2), (cx, cy - r * 0.3)], fill=back)
        draw.ellipse([cx + r * 0.35, cy - r * 0.95, cx + r * 0.75, cy - r * 0.55], fill=color)
    elif kind == "lighthouse":
        draw.polygon([(cx - r * 0.32, cy + r * 0.85), (cx - r * 0.18, cy - r * 0.45), (cx + r * 0.18, cy - r * 0.45), (cx + r * 0.32, cy + r * 0.85)], fill=color)
        draw.rectangle([cx - r * 0.24, cy - r * 0.72, cx + r * 0.24, cy - r * 0.45], fill=color)
        draw.polygon([(cx + r * 0.24, cy - r * 0.62), (cx + r * 1.1, cy - r * 0.95), (cx + r * 1.1, cy - r * 0.3)], fill=color)
        draw.polygon([(cx - r * 0.24, cy - r * 0.62), (cx - r * 1.1, cy - r * 0.95), (cx - r * 1.1, cy - r * 0.3)], fill=color)
        for k in range(2):
            y = cy + r * (0.0 + 0.4 * k)
            draw.rectangle([cx - r * 0.3, y, cx + r * 0.3, y + r * 0.13], fill=back)
    elif kind == "cloud":
        for ox, oy, rr in [(-0.45, 0.2, 0.42), (0.05, -0.12, 0.55), (0.5, 0.2, 0.4)]:
            draw.ellipse([cx + (ox - rr) * r, cy + (oy - rr) * r, cx + (ox + rr) * r, cy + (oy + rr) * r], fill=color)
        draw.rectangle([cx - 0.45 * r, cy + 0.15 * r, cx + 0.5 * r, cy + 0.62 * r], fill=color)
    elif kind == "tyre":
        draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=color)
        draw.ellipse([cx - r * 0.5, cy - r * 0.5, cx + r * 0.5, cy + r * 0.5], fill=back)
        for k in range(12):
            ang = k / 12 * math.tau
            x0, y0 = cx + math.cos(ang) * r * 0.72, cy + math.sin(ang) * r * 0.72
            draw.ellipse([x0 - r * 0.09, y0 - r * 0.09, x0 + r * 0.09, y0 + r * 0.09], fill=back)
    elif kind == "hands":
        draw.ellipse([cx - r * 0.95, cy - r * 0.55, cx + r * 0.15, cy + r * 0.55], outline=color, width=int(r * 0.2))
        draw.ellipse([cx - r * 0.15, cy - r * 0.55, cx + r * 0.95, cy + r * 0.55], outline=color, width=int(r * 0.2))


def fit_font(path, text, max_w, max_h):
    size = max_h
    while size > 10:
        font = ImageFont.truetype(path, size)
        box = font.getbbox(text)
        if box[2] - box[0] <= max_w and box[3] - box[1] <= max_h:
            return font
        size -= 2
    return ImageFont.truetype(path, size)


def make_ad(text, c0, c1, fg, kind, font_name):
    img = Image.new("RGB", (W, H), c0)
    draw = ImageDraw.Draw(img)
    background(draw, c0, c1, kind)
    has_icon = kind not in ("goal",)
    icon_size = 84
    text_area = W - 120 - (icon_size + 40 if has_icon else 0)
    font = fit_font(os.path.join(FONT_DIR, font_name), text, text_area, 78 if kind != "goal" else 104)
    box = font.getbbox(text)
    tw, th = box[2] - box[0], box[3] - box[1]
    total = tw + (icon_size + 34 if has_icon else 0)
    x0 = (W - total) / 2
    if has_icon:
        icon(draw, kind, x0 + icon_size / 2, H / 2, icon_size, fg, lerp(c0, c1, 0.5))
        x0 += icon_size + 34
    draw.text((x0 - box[0], (H - th) / 2 - box[1]), text, font=font, fill=fg)
    # Filete superior e inferior (también separa los anuncios en los mipmaps del atlas).
    edge = lerp(c0, (0, 0, 0), 0.45)
    draw.rectangle([0, 0, W, 3], fill=edge)
    draw.rectangle([0, H - 4, W, H], fill=edge)
    return img


def main():
    atlas = Image.new("RGB", (W, H * len(ADS)))
    for i, ad in enumerate(ADS):
        atlas.paste(make_ad(*ad), (0, i * H))
    out = os.path.join(ROOT, "assets", "stadium", "ads.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    atlas.save(out, optimize=True)
    print("atlas guardado en", out)


if __name__ == "__main__":
    main()
