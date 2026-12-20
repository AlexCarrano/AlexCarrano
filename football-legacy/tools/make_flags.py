#!/usr/bin/env python3
"""Dibuja las banderas de las selecciones: assets/flags/<código>.png, 240 x 160 (3:2).

Son dibujos propios y simplificados de las banderas nacionales (formas geométricas, sin
escudos detallados), hechos a 4 veces el tamaño y reducidos para suavizar los bordes.

Uso: python3 tools/make_flags.py
"""
import math
import os

from PIL import Image, ImageChops, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT_DIR = os.path.join(ROOT, "assets", "flags")
W, H = 240, 160
S = 4  # sobremuestreo
SUN = (246, 180, 14)
SUN_EDGE = (133, 52, 10)


class Canvas:
    """Coordenadas en unidades de la altura: x de 0 a 1,5 e y de 0 a 1."""

    def __init__(self, bg):
        self.img = Image.new("RGB", (W * S, H * S), bg)
        self.d = ImageDraw.Draw(self.img)
        self.k = H * S

    def p(self, x, y):
        return (x * self.k, y * self.k)

    def rect(self, x0, y0, x1, y1, color):
        self.d.rectangle([self.p(x0, y0), self.p(x1, y1)], fill=color)

    def poly(self, pts, color):
        self.d.polygon([self.p(x, y) for x, y in pts], fill=color)

    def circle(self, cx, cy, r, color):
        self.d.ellipse([self.p(cx - r, cy - r), self.p(cx + r, cy + r)], fill=color)

    def ellipse(self, cx, cy, rx, ry, color):
        self.d.ellipse([self.p(cx - rx, cy - ry), self.p(cx + rx, cy + ry)], fill=color)

    def ring(self, cx, cy, r, color, width):
        self.d.ellipse([self.p(cx - r, cy - r), self.p(cx + r, cy + r)], outline=color, width=max(1, int(width * self.k)))

    def line(self, pts, color, width):
        self.d.line([self.p(x, y) for x, y in pts], fill=color, width=max(1, int(width * self.k)), joint="curve")

    def hbands(self, colors, weights=None):
        weights = weights or [1] * len(colors)
        total = float(sum(weights))
        y = 0.0
        for c, w in zip(colors, weights):
            self.rect(0, y, 1.5, y + w / total + 0.002, c)
            y += w / total

    def vbands(self, colors):
        n = len(colors)
        for i, c in enumerate(colors):
            self.rect(1.5 * i / n, 0, 1.5 * (i + 1) / n + 0.002, 1, c)

    def save(self, name):
        os.makedirs(OUT_DIR, exist_ok=True)
        self.img.resize((W, H), Image.LANCZOS).save(os.path.join(OUT_DIR, name + ".png"), optimize=True)


def star_points(cx, cy, r_out, r_in, n=5, rot=-90.0):
    pts = []
    for i in range(n * 2):
        r = r_out if i % 2 == 0 else r_in
        a = math.radians(rot + i * 180.0 / n)
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def sun(c, cx, cy, r):
    """Sol de rayos rectos y ondulados alternos con un disco en el centro."""
    rays = []
    for i in range(32):
        a = math.radians(i * 360.0 / 32)
        long_ray = i % 2 == 0
        r1 = r * (1.0 if long_ray else 0.86)
        half = math.radians(4.2 if long_ray else 3.2)
        rays.append([(cx + r * 0.5 * math.cos(a - half * 2.2), cy + r * 0.5 * math.sin(a - half * 2.2)),
                     (cx + r1 * math.cos(a), cy + r1 * math.sin(a)),
                     (cx + r * 0.5 * math.cos(a + half * 2.2), cy + r * 0.5 * math.sin(a + half * 2.2))])
    for ray in rays:
        c.poly(ray, SUN)
    c.circle(cx, cy, r * 0.52, SUN_EDGE)
    c.circle(cx, cy, r * 0.47, SUN)


def argentina():
    c = Canvas((255, 255, 255))
    c.hbands([(116, 172, 223), (255, 255, 255), (116, 172, 223)])
    sun(c, 0.75, 0.5, 0.15)
    c.save("argentina")


def francia():
    c = Canvas((255, 255, 255))
    c.vbands([(0, 85, 164), (255, 255, 255), (239, 65, 53)])
    c.save("francia")


def brasil():
    c = Canvas((0, 156, 59))
    c.poly([(0.13, 0.5), (0.75, 0.085), (1.37, 0.5), (0.75, 0.915)], (255, 223, 0))
    c.circle(0.75, 0.5, 0.255, (0, 39, 118))
    # Franja blanca en arco a través del globo, recortada al círculo.
    band = Image.new("L", c.img.size, 0)
    bd = ImageDraw.Draw(band)
    cx, cy, r0, r1 = 0.66, 1.62, 1.06, 1.12
    bd.ellipse([c.p(cx - r1, cy - r1), c.p(cx + r1, cy + r1)], fill=255)
    bd.ellipse([c.p(cx - r0, cy - r0), c.p(cx + r0, cy + r0)], fill=0)
    disk = Image.new("L", c.img.size, 0)
    ImageDraw.Draw(disk).ellipse([c.p(0.75 - 0.255, 0.5 - 0.255), c.p(0.75 + 0.255, 0.5 + 0.255)], fill=255)
    c.img.paste((255, 255, 255), (0, 0), ImageChops.darker(band, disk))
    for sx, sy, sr in [(0.62, 0.62, 0.012), (0.70, 0.67, 0.010), (0.78, 0.64, 0.014), (0.86, 0.60, 0.010),
                       (0.66, 0.72, 0.010), (0.75, 0.73, 0.012), (0.84, 0.70, 0.011), (0.91, 0.55, 0.009),
                       (0.56, 0.56, 0.009), (0.80, 0.56, 0.009)]:
        c.circle(sx, sy, sr, (255, 255, 255))
    c.save("brasil")


def alemania():
    c = Canvas((0, 0, 0))
    c.hbands([(0, 0, 0), (221, 0, 0), (255, 206, 0)])
    c.save("alemania")


def espana():
    c = Canvas((170, 21, 27))
    c.hbands([(170, 21, 27), (241, 191, 0), (170, 21, 27)], [1, 2, 1])
    c.save("espana")


def inglaterra():
    c = Canvas((255, 255, 255))
    c.rect(0.65, 0, 0.85, 1, (206, 17, 36))
    c.rect(0, 0.4, 1.5, 0.6, (206, 17, 36))
    c.save("inglaterra")


def portugal():
    c = Canvas((255, 0, 0))
    c.rect(0, 0, 0.6, 1, (0, 102, 0))
    gold = (255, 204, 0)
    cx, cy = 0.6, 0.5
    # Esfera armilar: aro y bandas doradas sobre el fondo verde y rojo.
    c.ring(cx, cy, 0.235, gold, 0.035)
    c.line([(cx - 0.215, cy - 0.06), (cx + 0.215, cy - 0.06)], gold, 0.025)
    c.line([(cx - 0.215, cy + 0.06), (cx + 0.215, cy + 0.06)], gold, 0.025)
    c.line([(cx - 0.17, cy - 0.13), (cx + 0.17, cy + 0.13)], gold, 0.022)
    c.line([(cx - 0.17, cy + 0.13), (cx + 0.17, cy - 0.13)], gold, 0.022)
    # Escudo: rojo con borde y campo blanco con cinco escudetes azules.
    c.rect(cx - 0.105, cy - 0.13, cx + 0.105, cy + 0.04, (255, 0, 0))
    c.ellipse(cx, cy + 0.04, 0.105, 0.1, (255, 0, 0))
    c.rect(cx - 0.072, cy - 0.1, cx + 0.072, cy + 0.03, (255, 255, 255))
    c.ellipse(cx, cy + 0.03, 0.072, 0.072, (255, 255, 255))
    for dx, dy in [(0, -0.055), (-0.04, 0.0), (0, 0.0), (0.04, 0.0), (0, 0.055)]:
        c.rect(cx + dx - 0.014, cy + dy - 0.018, cx + dx + 0.014, cy + dy + 0.014, (0, 51, 153))
    c.save("portugal")


def paises_bajos():
    c = Canvas((255, 255, 255))
    c.hbands([(174, 28, 40), (255, 255, 255), (33, 70, 139)])
    c.save("paises_bajos")


def italia():
    c = Canvas((255, 255, 255))
    c.vbands([(0, 146, 70), (255, 255, 255), (206, 43, 55)])
    c.save("italia")


def croacia():
    c = Canvas((255, 255, 255))
    c.hbands([(255, 0, 0), (255, 255, 255), (23, 23, 150)])
    red, white = (230, 20, 30), (255, 255, 255)
    x0, y0, cell, n = 0.75 - 0.125, 0.3, 0.05, 5
    # Escudo ajedrezado: cuadrícula de 5 x 5 con la parte de abajo redondeada.
    c.rect(x0 - 0.012, y0 - 0.012, x0 + n * cell + 0.012, y0 + 0.2, (23, 23, 150))
    c.ellipse(0.75, y0 + 0.2, 0.125 + 0.012, 0.16 + 0.012, (23, 23, 150))
    shield = Image.new("L", c.img.size, 0)
    sd = ImageDraw.Draw(shield)
    sd.rectangle([c.p(x0, y0), c.p(x0 + n * cell, y0 + 0.2)], fill=255)
    sd.ellipse([c.p(0.75 - 0.125, y0 + 0.2 - 0.16), c.p(0.75 + 0.125, y0 + 0.2 + 0.16)], fill=255)
    checks = Image.new("RGB", c.img.size, white)
    cd = ImageDraw.Draw(checks)
    for row in range(8):
        for col in range(n):
            if (row + col) % 2 == 0:
                cd.rectangle([c.p(x0 + col * cell, y0 + row * cell), c.p(x0 + (col + 1) * cell, y0 + (row + 1) * cell)], fill=red)
    c.img.paste(checks, (0, 0), shield)
    # Corona: cinco escudetes sobre el escudo.
    for i in range(5):
        bx = x0 + i * cell + cell * 0.5
        c.ellipse(bx, y0 - 0.045, cell * 0.42, 0.035, (60, 120, 200) if i % 2 == 0 else (23, 23, 150))
    c.save("croacia")


def uruguay():
    c = Canvas((255, 255, 255))
    blue = (0, 56, 168)
    for i in range(9):
        if i % 2 == 1:
            c.rect(0, i / 9.0, 1.5, (i + 1) / 9.0 + 0.002, blue)
    c.rect(0, 0, 5 / 9.0, 5 / 9.0, (255, 255, 255))
    sun(c, 2.5 / 9.0, 2.5 / 9.0, 0.17)
    c.save("uruguay")


def colombia():
    c = Canvas((252, 209, 22))
    c.hbands([(252, 209, 22), (0, 56, 147), (206, 17, 38)], [2, 1, 1])
    c.save("colombia")


def marruecos():
    c = Canvas((193, 39, 45))
    pts = star_points(0.75, 0.53, 0.27, 0.27)[::2]  # los cinco vértices
    green = (0, 98, 51)
    order = [0, 2, 4, 1, 3, 0]
    c.line([pts[i] for i in order], green, 0.045)
    c.save("marruecos")


def senegal():
    c = Canvas((255, 255, 255))
    c.vbands([(0, 133, 63), (253, 239, 66), (227, 27, 35)])
    c.poly(star_points(0.75, 0.52, 0.17, 0.068), (0, 133, 63))
    c.save("senegal")


def mexico():
    c = Canvas((255, 255, 255))
    c.vbands([(0, 104, 71), (255, 255, 255), (206, 17, 38)])
    # Emblema simplificado: corona de hojas, nopal y el águila (silueta).
    green, brown, dark = (0, 104, 71), (140, 90, 43), (90, 56, 25)
    c.line([(0.62, 0.55), (0.64, 0.66), (0.75, 0.72), (0.86, 0.66), (0.88, 0.55)], green, 0.03)
    c.ellipse(0.75, 0.6, 0.05, 0.03, (60, 140, 60))
    c.ellipse(0.75, 0.46, 0.075, 0.105, brown)
    c.poly([(0.69, 0.40), (0.62, 0.30), (0.70, 0.36)], dark)
    c.poly([(0.81, 0.40), (0.88, 0.30), (0.80, 0.36)], dark)
    c.circle(0.77, 0.35, 0.03, dark)
    c.save("mexico")


def japon():
    c = Canvas((255, 255, 255))
    c.circle(0.75, 0.5, 0.3, (188, 0, 45))
    c.save("japon")


if __name__ == "__main__":
    for fn in [argentina, francia, brasil, alemania, espana, inglaterra, portugal, paises_bajos, italia,
               croacia, uruguay, colombia, marruecos, senegal, mexico, japon]:
        fn()
    print("banderas en", OUT_DIR)
