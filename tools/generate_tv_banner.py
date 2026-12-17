#!/usr/bin/env python3
"""Generate the Android TV launcher banner (320x180) for Montala.

Usage:
    python3 tools/generate_tv_banner.py

The banner is what the leanback launcher shows for the app. Android expects a
320x180 PNG in `drawable-xhdpi` (see
https://developer.android.com/training/tv/start/start#banner). Persian shaping
needs Pillow built with Raqm; the script fails loudly otherwise.
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, features

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "android/app/src/main/res/drawable-xhdpi/tv_banner.png"
FONT_BOLD = ROOT / "assets/fonts/Vazirmatn-Bold.ttf"
FONT_REGULAR = ROOT / "assets/fonts/Vazirmatn-Regular.ttf"

BRAND = (0x0F, 0x76, 0x6E)  # MontalaColors.brand
BRAND_DARK = (0x0B, 0x5A, 0x55)
GOLD = (0xC0, 0x8A, 0x2E)
CREAM = (0xFC, 0xFA, 0xF7)


def main() -> None:
    if not features.check("raqm"):
        raise SystemExit("Pillow needs Raqm for Persian text shaping")

    w, h = 320, 180
    img = Image.new("RGB", (w, h), BRAND)
    d = ImageDraw.Draw(img)

    # Soft diagonal band and a gold baseline: a calm, TV-legible backdrop.
    d.polygon([(0, h), (w, h), (w, h - 46), (0, h - 18)], fill=BRAND_DARK)
    d.rectangle([0, h - 4, w, h], fill=GOLD)

    # A small upward trend line, echoing the profit/loss tool.
    pts = [(24, 132), (52, 118), (78, 126), (108, 100), (136, 108), (164, 82)]
    d.line(pts, fill=GOLD, width=4, joint="curve")
    d.ellipse([160, 78, 168, 86], fill=CREAM)

    title_font = ImageFont.truetype(str(FONT_BOLD), 52)
    sub_font = ImageFont.truetype(str(FONT_REGULAR), 17)

    d.text((w - 24, 40), "مُنتَلا", font=title_font, fill=CREAM,
           anchor="ra", direction="rtl", language="fa")
    d.text((w - 24, 104), "جعبه‌ابزار دارایی‌های ایرانی", font=sub_font,
           fill=(0xF6, 0xEB, 0xD6), anchor="ra", direction="rtl", language="fa")

    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT, "PNG")
    print(f"wrote {OUT.relative_to(ROOT)} ({w}x{h})")


if __name__ == "__main__":
    main()
