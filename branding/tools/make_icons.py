#!/usr/bin/env python3
"""Build every icon/logo raster the client needs from branding/assets/logo.svg.

Output goes to branding/assets/generated/; apply_brand.py copies it into the source tree.
Needs: rsvg-convert (apt: librsvg2-bin) and Pillow (pip: pillow).
Run again whenever you change logo.svg, APP_NAME or the colours.
"""
import io
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
BRAND = HERE.parent
ASSETS = BRAND / "assets"
OUT = ASSETS / "generated"
sys.path.insert(0, str(HERE))
from brandenv import load_brand  # noqa: E402


def svg_to_png(size: int) -> Image.Image:
    if not shutil.which("rsvg-convert"):
        sys.exit("rsvg-convert not found (apt install librsvg2-bin)")
    data = subprocess.run(
        ["rsvg-convert", "-w", str(size), "-h", str(size), str(ASSETS / "logo.svg")],
        check=True,
        capture_output=True,
    ).stdout
    return Image.open(io.BytesIO(data)).convert("RGBA")


def save_png(img: Image.Image, name: str) -> None:
    p = OUT / name
    p.parent.mkdir(parents=True, exist_ok=True)
    img.save(p, optimize=True)


def wordmark(app_name: str, text_rgb, height: int = 120, width: int = 600) -> Image.Image:
    """Icon + product name, max 300x60 logical (rendered @2x)."""
    img = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    icon = svg_to_png(height - 16)
    img.alpha_composite(icon, (0, 8))
    font = ImageFont.truetype(str(ASSETS / "fonts" / "Vazirmatn-Bold.ttf"), int(height * 0.5))
    d = ImageDraw.Draw(img)
    x = height + 8
    bbox = d.textbbox((0, 0), app_name, font=font)
    y = (height - (bbox[3] - bbox[1])) // 2 - bbox[1]
    d.text((x, y), app_name, font=font, fill=text_rgb)
    used = min(width, x + bbox[2] + 8)
    return img.crop((0, 0, used, height))


def hex_rgb(h: str):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def main() -> None:
    brand = load_brand(allow_placeholders=True)
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir(parents=True)

    big = svg_to_png(1024)
    save_png(big, "icon.png")  # res/icon.png, flutter/assets/icon.png, mac-icon.png
    for s in (32, 64, 128):
        save_png(svg_to_png(s), f"{s}x{s}.png")
    save_png(svg_to_png(256), "128x128@2x.png")

    ico_sizes = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
    big.save(OUT / "icon.ico", sizes=ico_sizes)
    big.save(OUT / "tray-icon.ico", sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64)])

    # Android launcher icons (sizes per density)
    dens = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    fg = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}
    for k, s in dens.items():
        icon = svg_to_png(s)
        save_png(icon, f"android/mipmap-{k}/ic_launcher.png")
        mask = Image.new("L", (s, s), 0)
        ImageDraw.Draw(mask).ellipse((0, 0, s - 1, s - 1), fill=255)
        rnd = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        rnd.paste(icon, (0, 0), mask)
        save_png(rnd, f"android/mipmap-{k}/ic_launcher_round.png")
        # adaptive-icon foreground: logo in the central 66% safe zone
        f = fg[k]
        canvas = Image.new("RGBA", (f, f), (0, 0, 0, 0))
        inner = svg_to_png(int(f * 0.66))
        canvas.alpha_composite(inner, ((f - inner.width) // 2, (f - inner.height) // 2))
        save_png(canvas, f"android/mipmap-{k}/ic_launcher_foreground.png")

    # header logos shown at the top of the main window (light / dark theme)
    save_png(wordmark(brand["APP_NAME"], hex_rgb(brand["ACCENT_DARK"])), "logo_light.png")
    save_png(wordmark(brand["APP_NAME"], (255, 255, 255)), "logo_dark.png")
    print(f"icons written to {OUT}")


if __name__ == "__main__":
    main()
