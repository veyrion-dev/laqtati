#!/usr/bin/env python3
"""Laqtati icon: an original coral magnet-hook catching a cream play
triangle and lowering it into a teal tray, on deep ink.
Generates adaptive foreground, legacy + round mipmaps and a preview.
"""
import math
import os

from PIL import Image, ImageDraw

INK = (23, 19, 15, 255)
CORAL = (255, 90, 60, 255)
CORAL_DEEP = (230, 62, 34, 255)
CREAM = (247, 241, 232, 255)
TEAL = (14, 124, 123, 255)

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
RES = os.path.join(ROOT, "android", "app", "src", "main", "res")
S = 1024


def draw_mark(draw, scale=1.0, cx=512, cy=512, cut=(0,0,0,0)):
    """Draw the mark centred at (cx, cy); scale 1 = full 1024 canvas."""
    def X(v):
        return cx + (v - 512) * scale

    def Y(v):
        return cy + (v - 512) * scale

    def W(v):
        return v * scale

    # Magnet hook: thick U (two legs + curved bottom).
    leg_w = W(150)
    top = Y(150)
    bottom_curve_y = Y(560)
    left_x = X(300)
    right_x = X(724)
    # legs
    draw.rounded_rectangle([left_x, top, left_x + leg_w, bottom_curve_y],
                           radius=W(28), fill=CORAL)
    draw.rounded_rectangle([right_x - leg_w, top, right_x, bottom_curve_y],
                           radius=W(28), fill=CORAL)
    # curved bottom of the U
    draw.pieslice([left_x, bottom_curve_y - W(212), right_x, bottom_curve_y + W(212)],
                  start=0, end=180, fill=CORAL)
    # inner cut-out of the U
    inner = W(150)
    draw.rectangle([left_x + leg_w, top - W(4), right_x - leg_w, bottom_curve_y],
                   fill=cut)
    draw.pieslice([left_x + leg_w, bottom_curve_y - W(212) + inner,
                   right_x - leg_w, bottom_curve_y + W(212) - inner],
                  start=0, end=180, fill=cut)
    # cream pole tips
    tip_h = W(96)
    draw.rounded_rectangle([left_x, top, left_x + leg_w, top + tip_h],
                           radius=W(28), fill=CREAM)
    draw.rectangle([left_x, top + tip_h - W(28), left_x + leg_w, top + tip_h],
                   fill=CREAM)
    draw.rounded_rectangle([right_x - leg_w, top, right_x, top + tip_h],
                           radius=W(28), fill=CREAM)
    draw.rectangle([right_x - leg_w, top + tip_h - W(28), right_x, top + tip_h],
                   fill=CREAM)
    # Play triangle being caught, centred in the hook mouth.
    draw.polygon([(X(428), Y(512)), (X(428), Y(700)), (X(612), Y(606))],
                 fill=CREAM)
    # Tray: teal bar with raised lips.
    tray_y = Y(790)
    draw.rounded_rectangle([X(238), tray_y, X(786), tray_y + W(64)],
                           radius=W(32), fill=TEAL)
    draw.rounded_rectangle([X(238), tray_y - W(56), X(302), tray_y + W(64)],
                           radius=W(30), fill=TEAL)
    draw.rounded_rectangle([X(722), tray_y - W(56), X(786), tray_y + W(64)],
                           radius=W(30), fill=TEAL)


def full_icon(round_mask=False):
    img = Image.new("RGBA", (S, S), INK)
    # subtle warm glow behind the mark
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for r in range(430, 0, -10):
        alpha = int(26 * (1 - r / 430))
        gd.ellipse([512 - r, 470 - r, 512 + r, 470 + r],
                   fill=(255, 120, 70, alpha))
    img.alpha_composite(glow)
    draw_mark(ImageDraw.Draw(img), cut=INK)
    if round_mask:
        mask = Image.new("L", (S, S), 0)
        ImageDraw.Draw(mask).ellipse([0, 0, S, S], fill=255)
        out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        out.paste(img, (0, 0), mask)
        return out
    return img


def foreground():
    """Adaptive-icon foreground: transparent, mark in the safe zone.
    The U cut-out is punched with real transparency."""
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    draw_mark(ImageDraw.Draw(img), scale=0.72)
    return img


DENSITIES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
FG_DENSITIES = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}

if __name__ == "__main__":
    icon = full_icon()
    icon_round = full_icon(round_mask=True)
    fg = foreground()
    here = os.path.dirname(__file__)
    icon.save(os.path.join(here, "laqtati_icon_1024.png"))
    fg.save(os.path.join(here, "laqtati_foreground_1024.png"))
    # preview: icon + round + foreground-on-ink at launcher-ish sizes
    preview = Image.new("RGBA", (1024, 420), (247, 241, 232, 255))
    preview.alpha_composite(icon.resize((360, 360)), (30, 30))
    preview.alpha_composite(icon_round.resize((360, 360)), (420, 30))
    small = icon.resize((96, 96))
    preview.alpha_composite(small, (830, 60))
    preview.alpha_composite(icon.resize((48, 48)), (854, 190))
    preview.save(os.path.join(here, "preview.png"))
    for density, size in DENSITIES.items():
        folder = os.path.join(RES, f"mipmap-{density}")
        os.makedirs(folder, exist_ok=True)
        icon.resize((size, size), Image.LANCZOS).save(
            os.path.join(folder, "ic_launcher.png"))
        icon_round.resize((size, size), Image.LANCZOS).save(
            os.path.join(folder, "ic_launcher_round.png"))
    for density, size in FG_DENSITIES.items():
        folder = os.path.join(RES, f"mipmap-{density}")
        fg.resize((size, size), Image.LANCZOS).save(
            os.path.join(folder, "ic_launcher_foreground.png"))
    print("icon assets written")
