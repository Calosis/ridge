"""Turns the scenes that test/gallery/home_widget_scenes_test.dart drew into the
pictures that the widgets carry: WebP for Android, an asset catalogue for the
iPhone.

    python3 tools/home_widget_scenes.py scenes

Needs Pillow. The road and the rooms look the same at night in both themes, so
those are kept once. The iPhone draws its skies itself.
"""

import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(__file__).resolve().parent.parent
RES = ROOT / "android/app/src/main/res"
CATALOGUE = ROOT / "ios/RidgeWidgets/Scenes.xcassets"
INFO = {"author": "xcode", "version": 1}

# These lie over a road or a room, so what is around them stays clear.
OVER = ("widget_bus_", "widget_work_", "widget_class_")


def write(path: Path, contents: dict) -> None:
    path.write_text(json.dumps(contents, indent=2) + "\n")


def android(picture: Image.Image, name: str, dark: bool) -> int:
    folder = "drawable-night-nodpi" if dark else "drawable-nodpi"
    target = RES / folder / f"{name}.webp"
    picture.save(target, quality=84, alpha_quality=95, method=6)
    return target.stat().st_size


def iphone(picture: Image.Image, name: str, dark: bool, once: bool) -> int:
    name = name.removeprefix("widget_").replace("_", "-")
    folder = CATALOGUE / f"{name}.imageset"
    folder.mkdir(parents=True, exist_ok=True)
    target = folder / ("dark.png" if dark else "light.png")
    # 256 colours are enough for flat paint, and take a third of the room.
    if picture.mode == "RGBA":
        picture = picture.quantize(256, method=Image.Quantize.FASTOCTREE)
    else:
        picture = picture.quantize(256, dither=Image.Dither.FLOYDSTEINBERG)
    picture.save(target, optimize=True)
    images = [{"filename": "light.png", "idiom": "universal"}]
    if not once:
        appearance = {"appearance": "luminosity", "value": "dark"}
        images.append({"appearances": [appearance], "filename": "dark.png", "idiom": "universal"})
    write(folder / "Contents.json", {"images": images, "info": INFO})
    return target.stat().st_size


def main() -> None:
    CATALOGUE.mkdir(exist_ok=True)
    write(CATALOGUE / "Contents.json", {"info": INFO})
    webp = png = 0
    for source in sorted(Path(sys.argv[1]).glob("widget_*.png")):
        name, look = source.stem.rsplit("-", 1)
        sky = "_sky_" in name
        once = "_night" in name and not sky
        if once and look == "day":
            continue
        dark = look == "night" and not once
        picture = Image.open(source)
        if not name.startswith(OVER):
            picture = picture.convert("RGB")
        webp += android(picture, name, dark)
        if not sky:
            png += iphone(picture, name, dark, once)
    print(f"Android {webp / 1024:.0f} KB, iPhone {png / 1024:.0f} KB")


main()
