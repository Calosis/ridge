#!/usr/bin/env python3
"""Draws Ridge's icon and start screens: the sun going down behind Table Mountain.

    python3 tools/generate_ridge_branding.py

One run makes everything again: the pictures in assets/branding, and every size
that Android and the iPhone ask for. Needs Python 3 and ImageMagick with librsvg.

The outline is Ridge's own trace of the mountain (lib/ui/landscape/
mountain_trace.dart), without any extra stretching. An icon is small, so of all
the faces of the rock only the few biggest are left, with fewer corners.
"""

import json
import math
import pathlib
import re
import subprocess
from concurrent.futures import ThreadPoolExecutor

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/branding"
RES = ROOT / "android/app/src/main/res"
ASSETS = ROOT / "ios/Runner/Assets.xcassets"

# Everything is drawn on a square of 1024: what a phone shows of the icon. On
# Android that is 72 of the 108 dp of each layer, and the art goes on around it,
# because launchers move the two layers against each other.
SIZE = 1024
BLEED = 256
FULL = (0, 0, SIZE, SIZE)
LAYER = (-BLEED, -BLEED, SIZE + 2 * BLEED, SIZE + 2 * BLEED)
EVERYWHERE = 'x="-256" y="-256" width="1536" height="1536"'

DAY = dict(
    rings=["#533B7C", "#8C4A80", "#D5656D", "#F79A62", "#FFD080"],
    rock=["#33265A", "#3D2C62", "#7D4C78"],
    shade="#1D1844", glow="#A8567A", hot="#FF9F69", rim="#FFD9B0", near="#1C1A42", shadow="#140A2C",
)
DARK = dict(
    rings=["#262150", "#583563", "#A2525F", "#DB7D57", "#FFBE66"],
    rock=["#261C48", "#2D2150", "#5F3A60"],
    shade="#14102F", glow="#874766", hot="#E68A5D", rim="#F0BE94", near="#100F28", shadow="#06040F",
)
# iOS puts its own colour on this one, from black to white.
GREY = dict(
    rings=["#2C2C2C", "#4A4A4A", "#7C7C7C", "#B4B4B4", "#FFFFFF"],
    rock=["#262626", "#2E2E2E", "#565656"],
    shade="#121212", glow="#6E6E6E", hot="#C4C4C4", rim="#E6E6E6", near="#0C0C0C", shadow="#000000",
)

# The sheets of the sky in front of the furthest one, down to the sun: their
# radius. The furthest fills the corners, so that no ring ends inside the icon.
SUN = (528, 566)
RADII = [488, 368, 264, 170]

# Where the trace stands on the icon.
SCALE = 3.6
MIDDLE = 380
TOP = 554
FOOT = TOP + 83.5 * SCALE

# The big faces of the rock, in units of the trace, after its own outlines
# (devilsPeak and table: east, west, eastSteep, westSteep).
SHADE = [
    [(200, 45), (215, 52), (247, 69), (249, 38), (228, 25), (200, 28)],
    [(257, 65), (267, 90), (272, 89), (271, 71), (280, 50), (268, 22), (261, 28), (262, 54)],
    [(308, 66), (313, 90), (331, 90), (332, 49), (321, 61)],
    [(383, 90), (394, 90), (395, 65), (401, 49), (407, 60), (411, 90), (438, 90),
     (440, 62), (445, 43), (450, 60), (452, 90), (456, 72), (461, 65), (464, 43),
     (470, 58), (473, 74), (482, 70), (483, 50), (495, 38), (494, 17), (481, 32),
     (464, 26), (456, 33), (437, 27), (429, 40), (423, 61), (409, 40), (401, 27),
     (394, 34), (393, 48), (383, 64)],
]
GLOW = [
    [(273, 90), (299, 72), (299, 55), (312, 38), (317, 16), (309, 11), (291, 41), (275, 64)],
    [(333, 90), (379, 90), (376, 62), (383, 43), (380, 7), (349, 13), (332, 27), (336, 48)],
]
HOT = [
    [(281, 88), (294, 78), (292, 60), (306, 34), (303, 26), (295, 37), (287, 62)],
    [(339, 90), (365, 90), (368, 59), (378, 42), (374, 34), (365, 42), (361, 57), (346, 62), (342, 50)],
    [(459, 90), (466, 90), (471, 66), (466, 66), (461, 73)],
    [(486, 72), (494, 68), (498, 45), (493, 44), (488, 53)],
]


def traced(name):
    """One skyline from the trace, as points in units with y up."""
    source = (ROOT / "lib/ui/landscape/mountain_trace.dart").read_text()
    block = source[source.index(f"static const {name} = MassifTrace("):]
    text = "".join(re.findall(r"'([^']*)'", re.search(r"skyline:\s*((?:'[^']*'\s*)+)", block).group(1)))
    x = y = 0
    points = []
    for pair in text.split():
        dx, dy = map(int, pair.split(","))
        x, y = x + dx, y + dy
        points.append((x / 10, y / 10))
    return points


def height(points, x):
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        if x0 <= x <= x1 and x1 > x0:
            return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
    return 0


def fewer(points, slack):
    """Leaves out the points that stand less than [slack] beside the line."""
    if len(points) < 3:
        return points
    (x0, y0), (x1, y1) = points[0], points[-1]
    length = math.dist(points[0], points[-1])
    off = [abs((x1 - x0) * (y0 - y) - (x0 - x) * (y1 - y0)) / length for x, y in points]
    far = max(range(len(off)), key=off.__getitem__)
    if off[far] <= slack:
        return [points[0], points[-1]]
    return fewer(points[: far + 1], slack)[:-1] + fewer(points[far:], slack)


def skyline(start=170, end=578):
    """Devil's Peak and Table Mountain as one outline."""
    lines = [traced("devilsPeak"), traced("table")]
    xs = sorted({x for line in lines for x, _ in line if start <= x <= end})
    xs = sorted(xs + [(a + b) / 2 for a, b in zip(xs, xs[1:])])
    return fewer([(x, max(height(line, x) for line in lines)) for x in xs], .9)


def number(value):
    return f"{value:.1f}".rstrip("0").rstrip(".")


def path(points, corner=0, closed=True):
    """A line along the points, with corners as round as scissors leave them."""
    out = ""
    last = len(points) - 1
    for i, (x, y) in enumerate(points):
        before, after = points[i - 1], points[(i + 1) % len(points)]
        if corner == 0 or (not closed and i in (0, last)):
            out += f"{'L' if out else 'M'}{number(x)} {number(y)}"
            continue
        a = min(corner / math.dist((x, y), before), .46)
        b = min(corner / math.dist((x, y), after), .46)
        out += (f"{'L' if out else 'M'}{number(x + (before[0] - x) * a)} {number(y + (before[1] - y) * a)}"
                f"Q{number(x)} {number(y)} {number(x + (after[0] - x) * b)} {number(y + (after[1] - y) * b)}")
    return out + ("Z" if closed else "")


def placed(points, scale=SCALE, middle=MIDDLE, at=512, foot=FOOT):
    return [(at + (x - middle) * scale, foot - y * scale) for x, y in points]


def mountain(down=1400, **place):
    line = placed(skyline(), **place)
    return path([(line[0][0], down), *line, (line[-1][0], down)], 8)


def gradient(name, colours, top, bottom):
    stops = "".join(
        f'<stop offset="{i / (len(colours) - 1):.3f}" stop-color="{colour}"/>'
        for i, colour in enumerate(colours))
    return (f'<linearGradient id="{name}" gradientUnits="userSpaceOnUse" x1="0" x2="0" '
            f'y1="{number(top)}" y2="{number(bottom)}">{stops}</linearGradient>')


def sheet(look, shape, fill, lift, soft, strength):
    """A piece of paper, and the shadow it throws on the one behind it."""
    return (f'<g transform="translate(0 {lift})" fill="{look["shadow"]}" fill-opacity="{strength}" '
            f'filter="url(#soft{soft})">{shape}</g><g fill="{fill}">{shape}</g>')


DEFS = "".join(
    f'<filter id="soft{blur}" filterUnits="userSpaceOnUse" x="-420" y="-420" width="1864" '
    f'height="1864" color-interpolation-filters="sRGB"><feGaussianBlur stdDeviation="{blur}"/></filter>' for blur in (16, 20))


def sky(look):
    """The layer behind: the glow of the sun as sheets of cut paper."""
    x, y = SUN
    out = f'<rect {EVERYWHERE} fill="{look["rings"][0]}"/>'
    for radius, colour in zip(RADII, look["rings"][1:]):
        out += sheet(look, f'<circle cx="{x}" cy="{y}" r="{radius}"/>', colour, 6, 16, .5)
        out += (f'<circle cx="{x}" cy="{y}" r="{radius - 1.5}" fill="none" stroke="#FFFFFF" '
                f'stroke-opacity=".13" stroke-width="3"/>')
    return out


def rock(look):
    """The layer in front: the mountain, and the slope at its foot."""
    outline = mountain()
    faces = "".join(
        f'<path fill="{look[tone]}" fill-opacity="{strength}" '
        f'd="{"".join(path(placed(face), 4) for face in group)}"/>'
        for tone, strength, group in (("shade", .85, SHADE), ("glow", 1, GLOW), ("hot", 1, HOT)))
    slope = (f"M-300 {number(FOOT + 14)}C-60 {number(FOOT - 34)} 180 {number(FOOT - 22)} 430 {number(FOOT + 14)}"
             f"S900 {number(FOOT + 50)} 1330 {number(FOOT - 24)}V1400H-300Z")
    defs = (gradient("rock", look["rock"], TOP, FOOT + 24)
            + gradient("fade", ["#FFFFFF", "#FFFFFF", "#000000"], TOP - 90, FOOT - 6)
            + f'<clipPath id="inside"><path d="{outline}"/></clipPath>'
            + f'<mask id="fading" maskUnits="userSpaceOnUse" {EVERYWHERE}><rect {EVERYWHERE} fill="url(#fade)"/></mask>')
    body = (sheet(look, f'<path d="{outline}"/>', "url(#rock)", -5, 20, .55)
            + f'<g clip-path="url(#inside)"><g mask="url(#fading)">{faces}</g>'
            + f'<path d="{outline}" fill="none" stroke="{look["rim"]}" stroke-opacity=".6" stroke-width="5"/></g>'
            + sheet(look, f'<path d="{slope}"/>', look["near"], -5, 20, .5))
    return defs, body


def single():
    """One colour, for Android's themed icons: gaps do the work of the shadows."""
    outline, gap = mountain(), 24
    x, y = SUN
    lit = "".join(path(placed(face), 4) for face in GLOW)
    defs = (f'<clipPath id="inside"><path d="{outline}"/></clipPath>'
            f'<mask id="gap" maskUnits="userSpaceOnUse" {EVERYWHERE}><rect {EVERYWHERE} fill="#FFFFFF"/>'
            f'<path d="{outline}" fill="#000000" stroke="#000000" stroke-width="{2 * gap}" stroke-linejoin="round"/></mask>'
            f'<mask id="lit" maskUnits="userSpaceOnUse" {EVERYWHERE}><rect {EVERYWHERE} fill="#FFFFFF"/>'
            f'<path d="{lit}" fill="#000000" fill-opacity=".55"/></mask>')
    rings = "".join(
        f'<circle cx="{x}" cy="{y}" r="{radius}" fill="none" stroke="#FFFFFF" stroke-width="{width}" stroke-opacity="{strength}"/>'
        for radius, width, strength in ((300, 70, .7), (434, 66, .4)))
    return defs, (f'<path d="{outline}" fill="#FFFFFF" mask="url(#lit)"/><g mask="url(#gap)">'
                  f'<circle cx="{x}" cy="{y}" r="196" fill="#FFFFFF"/>{rings}</g>')


def svg(defs, body, box, size):
    x, y, width, tall = box
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" '
            f'viewBox="{number(x)} {number(y)} {number(width)} {number(tall)}"><defs>{defs}</defs>{body}</svg>\n')


def drawings():
    """Every picture by its name: what it shows, and whether it is see-through."""
    out = {}
    for name, look in (("ridge-icon", DAY), ("ridge-icon-dark", DARK), ("ridge-icon-tinted", GREY)):
        defs, front = rock(look)
        out[name] = (DEFS + defs, sky(look) + front, FULL, 1024, False)
    defs, front = rock(DAY)
    out["ridge-background"] = (DEFS, sky(DAY), LAYER, 1024, False)
    out["ridge-foreground"] = (DEFS + defs, front, LAYER, 1024, True)
    out["ridge-monochrome"] = (*single(), LAYER, 1024, True)
    # The start screens show the icon as a round piece of paper, 160 of 288 dp
    # wide. That is as big as Android draws an app's own icon there.
    wide = SIZE * 288 / 160
    box = ((SIZE - wide) / 2, (SIZE - wide) / 2, wide, wide)
    disc = '<circle cx="512" cy="512" r="512"/>'
    cut = f'{DEFS}{defs}<clipPath id="disc">{disc}</clipPath>'
    scene = f'<g clip-path="url(#disc)">{sky(DAY)}{front}</g>'
    out["ridge-splash"] = (cut, scene, box, 1152, True)
    out["ridge-splash-dark"] = (cut, scene, box, 1152, True)
    # Ridge itself goes on showing the start mark when the start takes longer.
    out["mark"] = (cut, scene, FULL, 640, True)
    # Phones older than Android 8 show the icon as it is, so it brings its shape.
    square = '<rect x="0" y="0" width="1024" height="1024" rx="210"/>'
    out["old-android"] = (f'{DEFS}{defs}<clipPath id="square">{square}</clipPath>',
                          f'<g clip-path="url(#square)">{sky(DAY)}{front}</g>', (-43, -43, 1110, 1110), 1024, True)
    return out


PNG = ["-define", "png:compression-level=9", "-define", "png:exclude-chunk=date,time"]
WEBP = ["-define", "webp:lossless=true", "-define", "webp:method=6", "-quality", "100"]


def draw(drawing, target, pixels):
    """Draws at four times the size, so that small icons come out smooth."""
    defs, body, box, _, clear = drawing
    large = pixels * 4 if pixels <= 512 else pixels * 2
    target.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        ["magick", "-background", "none", "svg:-", "-filter", "Box", "-resize", f"{pixels}x{pixels}",
         *([] if clear else ["-background", "black", "-alpha", "remove", "-alpha", "off"]),
         "-strip", "-depth", "8", *(WEBP if target.suffix == ".webp" else PNG),
         {".webp": "WEBP:"}.get(target.suffix, "PNG32:" if clear else "PNG24:") + str(target)],
        input=svg(defs, body, box, large), text=True, check=True)


def notification():
    """The mark in the status bar, 24 dp: the round icon with only its big shapes."""
    middle, radius, scale = 12, 11, 22 / SIZE
    table = middle - radius + (TOP + 8) * scale
    line = placed(skyline(), SCALE * scale, at=middle, foot=table + 83.5 * SCALE * scale)
    inside = [p for p in line if math.dist(p, (middle, middle)) < radius]

    def rim(outer, inner):
        """Where the line between two points crosses the edge of the round."""
        for _ in range(40):
            half = ((outer[0] + inner[0]) / 2, (outer[1] + inner[1]) / 2)
            outer, inner = (half, inner) if math.dist(half, (middle, middle)) > radius else (outer, half)
        return inner

    first, last = line.index(inside[0]), line.index(inside[-1])
    left, right = rim(line[first - 1], inside[0]), rim(line[last + 1], inside[-1])
    points = [left, *inside, right]
    rock = "M" + " ".join(f"{x:.2f},{y:.2f}" for x, y in points)
    rock += f" A{radius},{radius} 0 0,1 {left[0]:.2f},{left[1]:.2f}z"
    # A gap of 1 dp between the sun and the table is the least that stays open.
    level, sun, ring = table - 1.05, 4.9, 10
    centre = middle + (SUN[0] - 512) * scale
    glow = (f"M{centre - sun:.2f},{level:.2f}a{sun},{sun} 0 0,1 {2 * sun},0z")
    low = 12.2
    reach = math.sqrt(ring ** 2 - (low - middle) ** 2)
    arc = f"M{middle - reach:.2f},{low}A{ring},{ring} 0 1,1 {middle + reach:.2f},{low}"
    (RES / "drawable/ic_notification.xml").write_text(f'''<!-- Table Mountain and the sun. Drawn by tools/generate_ridge_branding.py. -->
<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
  <path android:fillColor="#FFFFFFFF" android:pathData="{rock}" />
  <path android:fillColor="#FFFFFFFF" android:pathData="{glow}" />
  <path android:strokeColor="#FFFFFFFF" android:strokeWidth="2" android:pathData="{arc}" />
</vector>
''')


DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def android(made):
    """Lossless WebP: the same pixels as a PNG in two thirds of the space."""
    for density, times in DENSITIES.items():
        for name in ("background", "foreground", "monochrome"):
            yield made[f"ridge-{name}"], RES / f"drawable-{density}/ic_launcher_{name}.webp", round(108 * times)
        yield made["old-android"], RES / f"mipmap-{density}/ic_launcher.webp", round(48 * times)
        # The same by day and at night, and on every version of Android.
        yield made["ridge-splash"], RES / f"drawable-{density}/splash.webp", round(288 * times)


def iphone(made):
    for times in (1, 2, 3):
        end = "" if times == 1 else f"@{times}x"
        for night, name in (("", "ridge-splash"), ("Dark", "ridge-splash-dark")):
            yield made[name], ASSETS / f"LaunchImage.imageset/LaunchImage{night}{end}.png", 288 * times
    folder = ASSETS / "AppIcon.appiconset"
    for entry in json.loads((folder / "Contents.json").read_text())["images"]:
        look = next((a["value"] for a in entry.get("appearances", [])), None)
        pixels = round(float(entry["size"].split("x")[0]) * int(entry["scale"][0]))
        yield made["ridge-icon" + (f"-{look}" if look else "")], folder / entry["filename"], pixels


if __name__ == "__main__":
    made = drawings()
    jobs = [*android(made), *iphone(made)]
    for name, (defs, body, box, pixels, _) in made.items():
        if name.startswith("ridge-"):
            (OUT / f"{name}.svg").write_text(svg(defs, body, box, pixels))
            jobs.append((made[name], OUT / f"{name}.png", pixels))
    jobs.append((made["mark"], OUT / "ridge-mark.webp", 640))
    notification()
    # The App Store icon stands in the list twice, under one name.
    jobs = {target: (drawing, target, pixels) for drawing, target, pixels in jobs}
    with ThreadPoolExecutor(6) as pool:
        list(pool.map(lambda job: draw(*job), jobs.values()))
    print(f"Drew {len(jobs)} pictures.")
