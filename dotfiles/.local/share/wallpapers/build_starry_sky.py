#!/usr/bin/env python3
"""Build the clean star-field wallpaper that sits behind the dashboard.

The stars use the Gruvbox Material medium dark palette (material foreground,
dark background) to paint a Doppler shift: reds, oranges and yellows read as
redshift, greens, aquas, blues and purples as blueshift, with a few neutral
fg0 stars in between. All seven accent colours appear.

* SKY_BASE (#1b1b1b) — the slate backdrop (Gruvbox Material bg_dim). Every
  background tint is mixed from it, so the rendered sky stays close to it.
"""

from __future__ import annotations

import random
from pathlib import Path

W, H = 1920, 1080
SEED = 21101984
OUT = Path(__file__).with_name("starry-night-sky.svg")

SKY_BASE = (0x1B, 0x1B, 0x1B)
WHITE = (0xFF, 0xFF, 0xFF)
BLACK = (0x00, 0x00, 0x00)

# Gruvbox Material medium dark accents (material foreground, dark background).
RED = (0xEA, 0x69, 0x62)
ORANGE = (0xE7, 0x8A, 0x4E)
YELLOW = (0xD8, 0xA6, 0x57)
GREEN = (0xA9, 0xB6, 0x65)
AQUA = (0x89, 0xB4, 0x82)
BLUE = (0x7D, 0xAE, 0xA3)
PURPLE = (0xD3, 0x86, 0x9B)
FG0 = (0xD4, 0xBE, 0x98)


def mix(base, toward, t):
    return tuple(round(a + (b - a) * t) for a, b in zip(base, toward))


def hexof(color):
    return "#%02x%02x%02x" % color


def tint(base, toward, t):
    """Mix `base` toward `toward` by `t` and return the hex colour."""
    return hexof(mix(base, toward, t))


def sky_shifted(step):
    """The sky base nudged lighter or darker."""
    return hexof(tuple(min(255, max(0, v + step)) for v in SKY_BASE))


def dither_channel(tag, value):
    """Dither channel centred on the sky base, so the noise neither lifts nor drops it."""
    slope = 0.25
    intercept = value / 255 - slope * 0.5
    return f'<feFunc{tag} type="linear" slope="{slope}" intercept="{intercept:.4f}"/>'


# Star colours: warm tones mark redshift, cool tones mark blueshift, and a
# few fg0 stars stay neutral. The weights keep the loud warm colours rarer
# than the calm cool ones.
STAR_PALETTE = (RED, ORANGE, YELLOW, FG0, GREEN, AQUA, BLUE, PURPLE)
STAR_WEIGHTS = (0.08, 0.12, 0.16, 0.08, 0.16, 0.14, 0.14, 0.12)
STAR_HEX = tuple(hexof(color) for color in STAR_PALETTE)


def starfield_uniform(palette, weights):
    out = []
    for _ in range(2800):
        x = random.uniform(2, W - 2)
        y = random.uniform(2, H - 2)
        r = random.choices([0.45, 0.6, 0.8, 1.05, 1.35, 1.7], [28, 32, 22, 11, 5, 2])[0]
        op = random.uniform(0.20, 0.68) + (r - 0.45) * 0.12
        c = random.choices(palette, weights)[0]
        out.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="{c}" '
                   f'opacity="{min(op, 0.95):.2f}"/>')
    for _ in range(46):
        x = random.uniform(20, W - 20)
        y = random.uniform(10, H - 10)
        r = random.uniform(1.25, 2.0)
        c = random.choices(palette, weights)[0]
        out.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r * 3.4:.1f}" fill="{c}" '
                   f'opacity="0.07"/>'
                   f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.1f}" fill="{c}" opacity="0.86"/>')
    return "\n".join(out)


def galactic_band(palette, weights):
    stars = []
    for _ in range(700):
        x = random.gauss(960, 360)
        y = random.gauss(430, 85)
        if not (-40 <= x <= 1960 and -40 <= y <= 1120):
            continue
        r = random.choices([0.4, 0.55, 0.7, 0.9, 1.2], [30, 32, 22, 12, 4])[0]
        op = random.uniform(0.08, 0.4)
        c = random.choices(palette, weights)[0]
        stars.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="{c}" opacity="{op:.2f}"/>')
    return '<g transform="rotate(-18 960 430)">' + "".join(stars) + '</g>'


def sparkle(cx, cy, r, color, opacity=0.8):
    q = r * 0.14
    d = (f"M{cx} {cy - r} Q{cx + q} {cy - q} {cx + r} {cy} "
         f"Q{cx + q} {cy + q} {cx} {cy + r} "
         f"Q{cx - q} {cy + q} {cx - r} {cy} "
         f"Q{cx - q} {cy - q} {cx} {cy - r} Z")
    return (f'<path d="{d}" fill="{color}" opacity="{opacity}"/>'
            f'<circle cx="{cx}" cy="{cy}" r="{r * 2.2}" fill="{color}" opacity="0.055"/>')


def build():
    random.seed(SEED)
    svg = f'''<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1920 1080"
     preserveAspectRatio="xMidYMid meet" shape-rendering="geometricPrecision">
<title>Nightfall — pure starry sky wallpaper</title>
<desc>A slate vector night sky on a {hexof(SKY_BASE)} base with thousands of stars in the
Gruvbox Material palette: warm reds, oranges and yellows mark redshift, cool greens,
aquas, blues and purples mark blueshift. No UI, just the wallpaper.</desc>
<defs>
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="{sky_shifted(3)}"/>
  <stop offset="0.5" stop-color="{hexof(SKY_BASE)}"/>
  <stop offset="1" stop-color="{sky_shifted(-3)}"/>
</linearGradient>
<radialGradient id="hazeIndigo" cx="0.5" cy="0.5" r="0.55">
  <stop offset="0" stop-color="{tint(SKY_BASE, WHITE, 0.16)}" stop-opacity="0.05"/>
  <stop offset="0.6" stop-color="{tint(SKY_BASE, WHITE, 0.07)}" stop-opacity="0.03"/>
  <stop offset="1" stop-color="{tint(SKY_BASE, WHITE, 0.07)}" stop-opacity="0"/>
</radialGradient>
<radialGradient id="hazeTeal" cx="0.5" cy="0.5" r="0.55">
  <stop offset="0" stop-color="{tint(SKY_BASE, BLUE, 0.14)}" stop-opacity="0.05"/>
  <stop offset="0.65" stop-color="{tint(SKY_BASE, BLUE, 0.06)}" stop-opacity="0.02"/>
  <stop offset="1" stop-color="{tint(SKY_BASE, BLUE, 0.06)}" stop-opacity="0"/>
</radialGradient>
<radialGradient id="hazeCool" cx="0.5" cy="0.5" r="0.55">
  <stop offset="0" stop-color="{tint(SKY_BASE, WHITE, 0.13)}" stop-opacity="0.04"/>
  <stop offset="0.65" stop-color="{tint(SKY_BASE, WHITE, 0.05)}" stop-opacity="0.02"/>
  <stop offset="1" stop-color="{tint(SKY_BASE, WHITE, 0.05)}" stop-opacity="0"/>
</radialGradient>
<radialGradient id="vignette" cx="0.5" cy="0.46" r="0.75">
  <stop offset="0.45" stop-color="{tint(SKY_BASE, BLACK, 0.45)}" stop-opacity="0"/>
  <stop offset="0.8" stop-color="{tint(SKY_BASE, BLACK, 0.45)}" stop-opacity="0.03"/>
  <stop offset="1" stop-color="{tint(SKY_BASE, BLACK, 0.45)}" stop-opacity="0.1"/>
</radialGradient>
<filter id="dither" x="0" y="0" width="100%" height="100%" color-interpolation-filters="sRGB">
  <feTurbulence type="fractalNoise" baseFrequency="0.78" numOctaves="3" stitchTiles="stitch"/>
  <feColorMatrix type="saturate" values="0"/>
  <feComponentTransfer>
    {dither_channel("R", SKY_BASE[0])}
    {dither_channel("G", SKY_BASE[1])}
    {dither_channel("B", SKY_BASE[2])}
    <feFuncA type="linear" slope="0" intercept="1"/>
  </feComponentTransfer>
</filter>
</defs>
<rect width="1920" height="1080" fill="url(#sky)"/>
<ellipse cx="250" cy="120" rx="820" ry="460" fill="url(#hazeIndigo)"/>
<ellipse cx="1710" cy="940" rx="680" ry="400" fill="url(#hazeTeal)"/>
<ellipse cx="1220" cy="20" rx="760" ry="250" fill="url(#hazeCool)"/>
<rect width="1920" height="1080" fill="url(#vignette)"/>
<!-- Dither the gentle background gradients so 8-bit output shows no banding. -->
<rect width="1920" height="1080" filter="url(#dither)" opacity="0.12"/>
{galactic_band(STAR_HEX, STAR_WEIGHTS)}
<g>{starfield_uniform(STAR_HEX, STAR_WEIGHTS)}</g>
{sparkle(278, 176, 5.5, hexof(YELLOW), 0.72)}
{sparkle(1692, 744, 6.5, hexof(AQUA), 0.62)}
{sparkle(862, 268, 3.6, hexof(PURPLE), 0.6)}
{sparkle(1430, 512, 3.2, hexof(BLUE), 0.55)}
{sparkle(118, 836, 4.6, hexof(ORANGE), 0.52)}
{sparkle(1838, 126, 3.4, hexof(GREEN), 0.6)}
</svg>'''
    OUT.write_text(svg, encoding="utf-8")
    print(f"wrote {OUT} ({OUT.stat().st_size / 1024:.1f} KiB)")


if __name__ == "__main__":
    build()
