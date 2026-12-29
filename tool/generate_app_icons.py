#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.12"
# dependencies = ["pillow==13.0.0"]
# ///
"""Generate platform icons from the artwork supplied by gemini-search."""

import json
from pathlib import Path

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
BRANDING = ROOT / "assets/branding"
BACKGROUND = (0x10, 0x48, 0x3D)
FOREGROUND = (0xF4, 0xF6, 0xF3)
RESAMPLE = Image.Resampling.LANCZOS


def save_png(image: Image.Image, path: Path, size: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.resize((size, size), RESAMPLE).save(path, optimize=True)


def master_icons() -> tuple[Image.Image, Image.Image]:
    with Image.open(BRANDING / "app_icon_source.jpg") as source:
        source = source.convert("RGB")
    if source.size != (1024, 1024):
        raise ValueError("The Gemini source must be a 1024 x 1024 square.")

    # Remove JPEG noise and match the app palette without redrawing the mark.
    luminance = source.convert("L")
    dark = luminance.getpixel((0, 0))
    light = luminance.getextrema()[1]
    alpha = luminance.point(
        [
            round(255 * max(0, min(1, ((value - dark) / (light - dark) - 0.05) / 0.9)))
            for value in range(256)
        ]
    )
    foreground = Image.new("RGBA", source.size, FOREGROUND)
    foreground.putalpha(alpha)
    icon = Image.new("RGB", source.size, BACKGROUND)
    icon.paste(foreground, mask=alpha)
    return icon, foreground


def rounded_tile(icon: Image.Image, inset: int, radius: int) -> Image.Image:
    size = icon.width - inset * 2
    mask = Image.new("L", (size, size))
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, size - 1, size - 1), radius=radius, fill=255
    )
    tile = icon.resize((size, size), RESAMPLE).convert("RGBA")
    tile.putalpha(mask)
    canvas = Image.new("RGBA", icon.size)
    canvas.paste(tile, (inset, inset))
    return canvas


def apple_icons(icon: Image.Image, folder: Path) -> None:
    manifest = json.loads((folder / "Contents.json").read_text())
    for entry in manifest["images"]:
        points = float(entry["size"].split("x")[0])
        scale = float(entry["scale"].removesuffix("x"))
        save_png(icon, folder / entry["filename"], round(points * scale))


def main() -> None:
    icon, foreground = master_icons()
    save_png(icon, BRANDING / "app_icon.png", 1024)
    save_png(foreground, BRANDING / "app_icon_foreground.png", 1024)

    android = ROOT / "android/app/src/main/res"
    for density, scale in {
        "mdpi": 1,
        "hdpi": 1.5,
        "xhdpi": 2,
        "xxhdpi": 3,
        "xxxhdpi": 4,
    }.items():
        folder = android / f"mipmap-{density}"
        save_png(icon, folder / "ic_launcher.png", round(48 * scale))
        # Android displays the middle 72dp of a 108dp adaptive layer.
        # Put the complete square artwork in that viewport to preserve padding.
        adaptive = Image.new("RGBA", (round(108 * scale),) * 2)
        mark = foreground.resize((round(72 * scale),) * 2, RESAMPLE)
        adaptive.paste(mark, (round(18 * scale),) * 2)
        save_png(adaptive, folder / "ic_launcher_foreground.png", adaptive.width)

    apple_icons(icon, ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset")
    apple_icons(
        rounded_tile(icon, inset=100, radius=184),
        ROOT / "macos/Runner/Assets.xcassets/AppIcon.appiconset",
    )

    desktop_icon = rounded_tile(icon, inset=40, radius=192)
    windows = ROOT / "windows/runner/resources/app_icon.ico"
    desktop_icon.save(
        windows,
        format="ICO",
        sizes=[(size, size) for size in (16, 24, 32, 48, 64, 128, 256)],
    )
    save_png(desktop_icon, ROOT / "linux/runner/resources/app_icon.png", 512)

    for size in (192, 512):
        for name in (f"Icon-{size}.png", f"Icon-maskable-{size}.png"):
            save_png(icon, ROOT / "web/icons" / name, size)
    save_png(icon, ROOT / "web/favicon.png", 32)
    print("Generated Android, iOS, macOS, Windows, Linux and Web icons.")


if __name__ == "__main__":
    main()
