#!/usr/bin/env python3
"""Compose App Store screenshots: a Carmine background, a caption above, the real app screen below.

Input:  AppStore/Screenshots/raw/<slot>/<name>.png   (captured from the simulators with -demo data)
Output: AppStore/Screenshots/final/<slot>/<NN>-<name>.png at the exact App Store Connect size for the slot.

No device bezels: Apple allows plain screenshots, and the caption sits above the screen, never on it.
Run:  python3 Tools/screenshots/compose.py
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2] / "AppStore" / "Screenshots"
FONT = "/System/Library/Fonts/SFNS.ttf"

# Carmine, matching the app's accent.
TOP = (176, 14, 31)
BOTTOM = (112, 6, 18)

# slot: canvas size, screenshot width share, headline size, subline size
SLOTS = {
    "iphone-6.9": ((1320, 2868), 0.80, 104, 52),
    "ipad-13": ((2064, 2752), 0.80, 118, 60),
    "duo-outer": ((1398, 2034), 0.74, 88, 46),
    "duo-inner": ((2853, 2007), 0.78, 104, 54),
}

CAPTIONS = {
    "iphone-6.9": [
        ("01-today", "The complete health\nand calorie app", "Food, fitness, water and mind in one place"),
        ("02-ai-log", "Just say\nwhat you ate", "Private on-device AI, matched to USDA nutrition"),
        ("03-search", "Every food,\nevery cuisine", "12,000+ foods, with dishes from around the world"),
        ("04-fitness", "Workouts built\nfor your gear", "Plans, guides and Apple Health sync"),
        ("06-water", "Hydration\nyou can see", "Every drink counts, calories included"),
        ("07-mind", "Breathe, check in,\nsleep better", "Mindful minutes and mood, saved to Health"),
        ("08-trends", "Progress that\nadapts to you", "Your target learns from your real weight trend"),
    ],
    "ipad-13": [
        ("01-today", "The complete health\nand calorie app", "Food, fitness, water and mind in one place"),
        ("02-fitness", "Workouts built for your gear", "Plans, guides and Apple Health sync"),
        ("03-water", "Hydration you can see", "Every drink counts, calories included"),
        ("04-trends", "Progress that adapts to you", "Your target learns from your real weight trend"),
    ],
    "duo-inner": [
        ("01-today", "Built for iPhone Duo", "Unfold for your whole day at a glance"),
        ("02-fitness", "Your training week, side by side", "Today's workout, your plan and activity together"),
        ("03-water", "Room for every drink", "Your hydration and the week ahead in one view"),
        ("04-mind", "Calm, in full view", "Breathing, mood and sleep on the big screen"),
    ],
    "duo-outer": [
        ("01-today", "Built for iPhone Duo", "Your day on the outer screen, folded"),
        ("02-water", "Log in a tap,\nfolded or open", "Every drink counts, calories included"),
    ],
}


def font(size, weight):
    f = ImageFont.truetype(FONT, size)
    f.set_variation_by_name(weight)
    return f


def gradient(size):
    w, h = size
    base = Image.new("RGB", (1, h))
    for y in range(h):
        t = y / max(h - 1, 1)
        base.putpixel((0, y), tuple(round(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3)))
    return base.resize((w, h))


def rounded(img, radius):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, img.width - 1, img.height - 1), radius=radius, fill=255)
    out = img.convert("RGBA")
    out.putalpha(mask)
    return out


def centered_text(draw, text, y, fnt, fill, width, spacing):
    lines = text.split("\n")
    for line in lines:
        box = draw.textbbox((0, 0), line, font=fnt)
        draw.text(((width - (box[2] - box[0])) / 2 - box[0], y), line, font=fnt, fill=fill)
        y += (box[3] - box[1]) + spacing
    return y


def compose(slot, name, headline, subline):
    (w, h), share, hsize, ssize = SLOTS[slot]
    canvas = gradient((w, h)).convert("RGBA")
    draw = ImageDraw.Draw(canvas)

    top = round(h * 0.055)
    y = centered_text(draw, headline, top, font(hsize, "Bold"), (255, 255, 255), w, round(hsize * 0.18))
    y = centered_text(draw, subline, y + round(ssize * 0.45), font(ssize, "Regular"), (255, 226, 229), w, 8)

    shot = Image.open(ROOT / "raw" / slot / f"{name}.png").convert("RGB")
    sw = round(w * share)
    sh = round(shot.height * sw / shot.width)
    gap = round(h * 0.035)
    avail = h - (y + gap) - round(h * 0.03)
    if sh > avail:  # fit by height when the caption leaves less room
        sh = avail
        sw = round(shot.width * sh / shot.height)
    shot = rounded(shot.resize((sw, sh), Image.LANCZOS), round(sw * 0.06))
    x, sy = (w - sw) // 2, y + gap

    shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((x, sy + 18, x + sw, sy + sh + 18), radius=round(sw * 0.06), fill=(40, 0, 6, 120))
    canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(40)))
    canvas.alpha_composite(shot, (x, sy))

    out = ROOT / "final" / slot / f"{name}.png"
    out.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(out, optimize=True)  # App Store Connect rejects images with transparency
    return out


if __name__ == "__main__":
    for slot, items in CAPTIONS.items():
        for name, headline, subline in items:
            path = compose(slot, name, headline, subline)
            with Image.open(path) as im:
                print(f"{slot}/{path.name}: {im.width} x {im.height}")
