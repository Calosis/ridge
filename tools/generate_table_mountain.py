#!/usr/bin/env python3
"""Traces Table Mountain, as seen from Bloubergstrand, into Dart const data.

The landscape in Ridge's headers is drawn from the real terrain. This script
ray-casts public elevation tiles from the beach at Bloubergstrand, splits the
view into depth layers (the Twelve Apostles, Table Mountain, Devil's Peak,
Lion's Head and Signal Hill), and reduces each one to a few flat shapes:

  * the skyline;
  * `east` / `west`: rock that turns towards the left or right of the picture,
    in two nested steps, so the app can relight it for any position of the sun;
  * `cliff`: the sandstone band above the vegetated talus slopes.

It also projects a scatter of streets in the city bowl (the lights at night)
and the two stations of the cableway, and traces the mountains across the Cape
Flats, which come into the picture on wide screens. Those stand 50 degrees
further east than they are drawn: the empty flats in between are left out.

    python3 tools/generate_table_mountain.py TILE_DIR [--out FILE]

TILE_DIR caches the elevation tiles; missing ones are downloaded. Needs numpy
and Pillow. The output is deterministic, so a rerun without edits is a no-op.

Elevation: Terrain Tiles on AWS (https://registry.opendata.aws/terrain-tiles/),
terrarium encoding, zoom 13 and 11. Around Cape Town this is SRTM, courtesy of USGS.
"""

import argparse
import dataclasses
import math
import pathlib
import urllib.request

import numpy as np
from PIL import Image

TILE_URL = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium"
EARTH = 6371000.0
# Light bends slightly with the earth, which hides less of the far ridges.
REFRACTION = 0.87



@dataclasses.dataclass(frozen=True)
class Grid:
    """A block of Web Mercator tiles."""

    zoom: int
    columns: range
    rows: range

    @property
    def world(self):
        return 2**self.zoom * 256

    @property
    def metres_per_cell(self):
        return 40075016.7 / self.world * math.cos(math.radians(33.95))


PENINSULA = Grid(13, range(4511, 4520), range(4911, 4923))
BOLAND = Grid(11, range(1129, 1135), range(1227, 1233))

# The viewer: the beach at Bloubergstrand, a few metres above the bay.
VIEW_LAT, VIEW_LON, EYE = -33.803, 18.462, 12.0

# The panorama, in units of roughly one logical pixel on a phone.
AZIMUTH_START, AZIMUTH_END = 172.0, 218.0
UNITS_PER_DEGREE = 18.0
# The mountain is broad and low from here. This keeps it broad, and lifts it a
# little to match the way people remember it.
VERTICAL_EXAGGERATION = 1.42
SAMPLES = 4  # Ray-cast samples per unit.
ROWS = int(4.4 * UNITS_PER_DEGREE * VERTICAL_EXAGGERATION * SAMPLES)

# Each massif, nearest last, outlined along the saddles that separate it from
# its neighbours. (longitude, latitude)
MASSIFS = {
    "apostles": [
        (18.20, -33.9585), (18.3975, -33.9600), (18.4045, -33.9660),
        (18.4200, -33.9850), (18.4600, -34.0000), (18.6000, -34.0000),
        (18.6000, -34.2000), (18.2000, -34.2000),
    ],
    "table": [
        (18.4080, -33.8800), (18.4700, -33.8800), (18.4700, -33.9800),
        (18.4400, -33.9900), (18.4200, -33.9850), (18.4045, -33.9665),
        (18.3980, -33.9610), (18.3300, -33.9610), (18.3300, -33.9440),
        (18.3850, -33.9420), (18.3980, -33.9420), (18.4120, -33.9300),
    ],
    "devilsPeak": [
        (18.6000, -33.8800), (18.6000, -34.2000), (18.4700, -34.2000),
        (18.4520, -33.9750), (18.4335, -33.9615), (18.4295, -33.9600),
        (18.4235, -33.9490), (18.4235, -33.9350), (18.4300, -33.8800),
    ],
    "lionsHead": [
        (18.3300, -33.9200), (18.3700, -33.9220), (18.3850, -33.9262),
        (18.3935, -33.9268), (18.4080, -33.9255), (18.4120, -33.9350),
        (18.3990, -33.9470), (18.3850, -33.9490), (18.3300, -33.9510),
    ],
    "signalHill": [
        (18.3300, -33.8900), (18.4200, -33.8900), (18.4250, -33.9150),
        (18.4080, -33.9255), (18.3935, -33.9268), (18.3850, -33.9262),
        (18.3700, -33.9220), (18.3300, -33.9200),
    ],
}

# How far a face has to turn before it belongs to a shape: the sideways part of
# its unit normal, in two steps, and the slope in degrees of the cliff band.
TURN = {
    "apostles": (0.12, 0.40),
    "table": (0.08, 0.27),
    "devilsPeak": (0.12, 0.32),
    "lionsHead": (0.14, 0.36),
    "signalHill": (0.16, 0.38),
}
# Surveyed summits. 30 m elevation data rounds these two off, by some 60 m in
# the case of Lion's Head. Devil's Peak gets a few metres extra to look sharp.
SUMMITS = {
    "devilsPeak": (-33.9535, 18.4400, 1012.0),
    "lionsHead": (-33.9350, 18.3890, 669.0),
}
CLIFF_SLOPE = {"apostles": 44, "table": 47, "devilsPeak": 44, "lionsHead": 40}

# The mountains behind Stellenbosch and Somerset West, by bearing, down to Sir
# Lowry's Pass. `right` is where the pass meets the panorama.
FAR_START, FAR_END, FAR_RIGHT = 98.0, 132.5, 190.0
FAR_DISTANCE = (27000, 78000)

# Lower station on Tafelberg Road, and the upper station on the western table.
CABLEWAY = [(-33.9483, 18.4031, 302.0), (-33.9571, 18.4028, 1067.0)]


# --- Terrain ---------------------------------------------------------------


def load_terrain(directory, grid):
    """Heights in metres, north up, one float per tile pixel."""
    directory.mkdir(parents=True, exist_ok=True)
    heights = np.zeros((len(grid.rows) * 256, len(grid.columns) * 256), np.float32)
    for column, x in enumerate(grid.columns):
        for row, y in enumerate(grid.rows):
            path = directory / f"{grid.zoom}_{x}_{y}.png"
            if not path.exists():
                url = f"{TILE_URL}/{grid.zoom}/{x}/{y}.png"
                with urllib.request.urlopen(url, timeout=30) as response:
                    path.write_bytes(response.read())
            rgb = np.asarray(Image.open(path).convert("RGB")).astype(np.float32)
            heights[row * 256 : (row + 1) * 256, column * 256 : (column + 1) * 256] = (
                rgb[..., 0] * 256 + rgb[..., 1] + rgb[..., 2] / 256 - 32768
            )
    return np.maximum(heights, 0)


def cell(lat, lon, grid=PENINSULA):
    """Position of a coordinate on the height grid (Web Mercator)."""
    x = (lon + 180) / 360 * grid.world - grid.columns[0] * 256
    y = (1 - np.arcsinh(np.tan(np.radians(lat))) / np.pi) / 2 * grid.world
    return x, y - grid.rows[0] * 256


def blur_axis(a, sigma, axis):
    radius = max(1, int(3 * sigma + 0.5))
    kernel = np.exp(-0.5 * (np.arange(-radius, radius + 1) / sigma) ** 2)
    kernel /= kernel.sum()
    pad = [(0, 0), (0, 0)]
    pad[axis] = (radius, radius)
    padded = np.pad(a, pad, mode="edge")
    out = np.zeros_like(a)
    for i, weight in enumerate(kernel):
        window = [slice(None), slice(None)]
        window[axis] = slice(i, i + a.shape[axis])
        out += weight * padded[tuple(window)]
    return out


def blur(a, sigma_x, sigma_y=None):
    return blur_axis(blur_axis(a, sigma_x, 1), sigma_y or sigma_x, 0)


def median3(a):
    """Removes single-cell spikes left by radar shadow, masts and buildings."""
    p = np.pad(a, 1, mode="edge")
    h, w = a.shape
    return np.median(
        np.stack([p[i : i + h, j : j + w] for i in range(3) for j in range(3)]), 0
    )


def sample(grid, x, y):
    x = np.clip(x, 0, grid.shape[1] - 2)
    y = np.clip(y, 0, grid.shape[0] - 2)
    i, j = y.astype(np.int32), x.astype(np.int32)
    u, v = (x - j).astype(np.float32), (y - i).astype(np.float32)
    north = grid[i, j] * (1 - u) + grid[i, j + 1] * u
    south = grid[i + 1, j] * (1 - u) + grid[i + 1, j + 1] * u
    return north * (1 - v) + south * v


def inside(polygon, x, y):
    result = np.zeros(x.shape, bool)
    for (xa, ya), (xb, yb) in zip(polygon, polygon[1:] + polygon[:1]):
        crosses = (ya > y) != (yb > y)
        result ^= crosses & (x < (xb - xa) * (y - ya) / ((yb - ya) or 1e-12) + xa)
    return result


# --- View ------------------------------------------------------------------


class View:
    """Every ray from the beach between two bearings, sampled over a distance."""

    def __init__(
        self,
        heights,
        grid=PENINSULA,
        bearings=(AZIMUTH_START, AZIMUTH_END),
        distance=(9000, 30000),
    ):
        self.heights = heights
        start, end = bearings
        self.columns = int((end - start) * UNITS_PER_DEGREE * SAMPLES)
        self.azimuth = start + (np.arange(self.columns) + 0.5) / (
            UNITS_PER_DEGREE * SAMPLES
        )
        step = 0.5 * grid.metres_per_cell if grid is not PENINSULA else 16.0
        self.distance = np.arange(*distance, step, dtype=np.float32)
        angle, distance = np.radians(self.azimuth)[:, None], self.distance[None, :]
        self.lat = VIEW_LAT + np.degrees(distance * np.cos(angle) / EARTH)
        self.lon = VIEW_LON + np.degrees(
            distance * np.sin(angle) / (EARTH * math.cos(math.radians(VIEW_LAT)))
        )
        self.x, self.y = cell(self.lat, self.lon, grid)
        on_map = (
            (self.x > 1)
            & (self.y > 1)
            & (self.x < heights.shape[1] - 3)
            & (self.y < heights.shape[0] - 3)
        )
        ground = sample(heights, self.x, self.y)
        self.land = on_map & (ground > 1)
        self.elevation = elevation_angle(ground, distance).astype(np.float32)

    def cast(self, polygon, slopes):
        """The skyline of one massif, and what each ray hits below it.

        Without a polygon, that is everything in view.
        """
        mine = self.land
        if polygon is not None:
            mine = mine & inside(polygon, self.lon, self.lat)
        running = np.maximum.accumulate(np.where(mine, self.elevation, -1), 1)
        skyline = to_units(running[:, -1])
        rows = np.radians(
            (np.arange(ROWS) + 0.5)
            / SAMPLES
            / (UNITS_PER_DEGREE * VERTICAL_EXAGGERATION)
        )
        hit = np.stack(
            [np.searchsorted(running[c], rows) for c in range(self.columns)], 1
        )
        visible = hit < len(self.distance)
        hit = np.minimum(hit, len(self.distance) - 1)
        columns = np.arange(self.columns)[None, :].repeat(ROWS, 0)
        x, y = self.x[columns, hit], self.y[columns, hit]
        east, north = -sample(slopes[1], x, y), sample(slopes[0], x, y)
        length = np.sqrt(east**2 + north**2 + 1)
        # Looking south, the right of the picture is roughly west.
        right = np.radians(self.azimuth + 90)[None, :]
        turn = (east * np.sin(right) + north * np.cos(right)) / length
        slope = np.degrees(np.arctan(np.hypot(east, north)))
        return skyline, visible, turn, slope


def elevation_angle(height, distance):
    drop = distance * distance / (2 * EARTH) * REFRACTION
    return np.arctan2(height - EYE - drop, distance)


def to_units(angle):
    return np.degrees(angle) * UNITS_PER_DEGREE * VERTICAL_EXAGGERATION


def project(lat, lon, height):
    """A single place as panorama units: (right, up)."""
    east = np.radians(lon - VIEW_LON) * EARTH * math.cos(math.radians(VIEW_LAT))
    north = np.radians(lat - VIEW_LAT) * EARTH
    azimuth = np.degrees(np.arctan2(east, north)) % 360
    up = to_units(elevation_angle(height, np.hypot(east, north)))
    return (azimuth - AZIMUTH_START) * UNITS_PER_DEGREE, up


# --- Shapes ----------------------------------------------------------------


def masked_blur(values, mask, sigma_x, sigma_y):
    """A blur that ignores everything outside the massif."""
    weight = blur(mask.astype(np.float32), sigma_x, sigma_y)
    total = blur(np.where(mask, values, 0).astype(np.float32), sigma_x, sigma_y)
    return np.where(weight > 0.02, total / np.maximum(weight, 0.02), np.nan)


def extend_up(field):
    """Continues a field above the skyline, where the app clips it."""
    out = field.copy()
    for row in range(1, out.shape[0]):
        gap = np.isnan(out[row])
        out[row, gap] = out[row - 1, gap]
    return np.where(np.isnan(out), -1e3, out)


# Directed segments of marching squares, by corner bits (NW 1, NE 2, SE 4, SW 8).
# Each names the cell edges it enters and leaves by, keeping the shape on one
# side, so that holes wind the other way round from the shapes around them.
SEGMENTS = {
    1: ["WN"], 2: ["NE"], 3: ["WE"], 4: ["ES"], 5: ["WN", "ES"], 6: ["NS"],
    7: ["WS"], 8: ["SW"], 9: ["SN"], 10: ["NE", "SW"], 11: ["SE"], 12: ["EW"],
    13: ["EN"], 14: ["NW"],
}  # fmt: skip


def contours(field, level):
    """Closed outlines of field > level, in units with y up."""
    f = np.pad(field - level, 1, constant_values=-1e3)
    above = f > 0
    code = (
        above[:-1, :-1] * 1 + above[:-1, 1:] * 2 + above[1:, 1:] * 4 + above[1:, :-1] * 8
    )
    links = {}

    def crossing(i, j, edge):
        a, b = {
            "N": ((i, j), (i, j + 1)),
            "S": ((i + 1, j), (i + 1, j + 1)),
            "W": ((i, j), (i + 1, j)),
            "E": ((i, j + 1), (i + 1, j + 1)),
        }[edge]
        return a, b

    for i, j in zip(*np.nonzero((code > 0) & (code < 15))):
        for enter, leave in SEGMENTS[code[i, j]]:
            links[crossing(i, j, enter)] = crossing(i, j, leave)

    def point(edge):
        (ia, ja), (ib, jb) = edge
        # A far-off value marks "outside": put the outline halfway instead.
        fa, fb = (np.clip(f[ia, ja], -0.5, 0.5), np.clip(f[ib, jb], -0.5, 0.5))
        t = fa / (fa - fb) if fa != fb else 0.5
        x, y = ja + (jb - ja) * t, ia + (ib - ia) * t
        return (x - 0.5) / SAMPLES, (y - 0.5) / SAMPLES

    rings = []
    while links:
        start, following = links.popitem()
        ring = [start]
        while following != start:
            ring.append(following)
            following = links.pop(following)
        rings.append(np.array([point(edge) for edge in ring]))
    return rings


def area(ring):
    x, y = ring[:, 0], ring[:, 1]
    return 0.5 * np.sum(x * np.roll(y, -1) - np.roll(x, -1) * y)


def simplify(points, tolerance):
    """Douglas-Peucker: keeps the corners, drops the noise between them."""
    keep = np.zeros(len(points), bool)
    keep[[0, -1]] = True
    stack = [(0, len(points) - 1)]
    while stack:
        a, b = stack.pop()
        if b - a < 2:
            continue
        chord = points[b] - points[a]
        offset = points[a + 1 : b] - points[a]
        length = math.hypot(*chord)
        if length < 1e-9:
            away = np.hypot(offset[:, 0], offset[:, 1])
        else:
            away = np.abs(chord[0] * offset[:, 1] - chord[1] * offset[:, 0]) / length
        far = int(np.argmax(away))
        if away[far] > tolerance:
            keep[a + 1 + far] = True
            stack += [(a, a + 1 + far), (a + 1 + far, b)]
    return points[keep]


def simplify_ring(ring, tolerance):
    # Anchor the ring at two far-apart points, then treat it as two lines.
    first = int(np.argmax(np.hypot(*(ring - ring.mean(0)).T)))
    ring = np.roll(ring, -first, 0)
    second = int(np.argmax(np.hypot(*(ring - ring[0]).T)))
    if second in (0, len(ring) - 1):
        return ring
    closed = np.vstack([ring, ring[:1]])
    there = simplify(closed[: second + 1], tolerance)
    back = simplify(closed[second:], tolerance)
    return np.vstack([there[:-1], back[:-1]])


def is_feature(ring, smallest):
    """Buttresses and ravines fall downhill. Small round patches are noise."""
    size = abs(area(ring))
    width, height = np.ptp(ring, axis=0)
    return size >= smallest * (1 if height > 1.7 * width else 4)


def shape(field, level, smallest, tolerance):
    rings = [r for r in contours(field, level) if is_feature(r, smallest)]
    rings = [simplify_ring(r, tolerance) for r in rings]
    return [r for r in rings if len(r) > 2]


def despike(skyline, width):
    """Opens the skyline: features thinner than width (in units) disappear."""
    radius = max(1, int(width * SAMPLES / 2))

    def slide(values, reduce):
        padded = np.pad(values, radius, mode="edge")
        return reduce(
            np.stack(
                [padded[i : i + len(values)] for i in range(2 * radius + 1)]
            ),
            0,
        )

    return slide(slide(skyline, np.min), np.max)


def sharpen(skyline, summit):
    """Gives a rounded summit its height back, as a point rather than a dome."""
    missing = max(0, project(*summit)[1] - skyline.max())
    point = skyline - blur_axis(skyline[None, :], 5 * SAMPLES, 1)[0]
    near = np.abs(np.arange(len(skyline)) - skyline.argmax()) < 14 * SAMPLES
    point = np.where(near, np.maximum(point, 0), 0)
    return skyline + missing * (point / point.max()) ** 1.3


def outline(skyline, tolerance):
    """The skyline from where the massif leaves the ground to where it returns."""
    above = np.nonzero(skyline > 0.4)[0]
    first, last = above[0], above[-1]
    x = (np.arange(len(skyline)) + 0.5) / SAMPLES
    line = np.stack([x, np.maximum(skyline, 0)], 1)[first : last + 1]
    line = simplify(line, tolerance)
    ends = np.array([[line[0, 0] - 1, 0]]), np.array([[line[-1, 0] + 1, 0]])
    return np.vstack([ends[0], line, ends[1]])


# --- City ------------------------------------------------------------------


def city_lights(view, heights):
    """Streets of the city bowl and its shoulders, thinning out uphill."""
    random = np.random.default_rng(1909)
    lat = random.uniform(-33.957, -33.900, 60000)
    lon = random.uniform(18.375, 18.475, 60000)
    height = sample(heights, *cell(lat, lon))
    north = sample(heights, *cell(lat + 0.001, lon))
    slope = np.abs(height - north) / 111
    # The bowl reaches up to about 200 m; the slopes of the hills are bare.
    lived_in = (
        (height > 6)
        & (height < 215)
        & (slope < 0.2)
        & (random.uniform(size=len(lat)) < np.exp(-height / 95))
    )
    x, y = project(lat, lon, height)
    # Most of the city sits in the bowl below the table.
    bowl = np.exp(-(((x - 400) / 95) ** 2))
    lived_in &= random.uniform(size=len(lat)) < 0.1 + 0.9 * bowl
    column = np.clip((x * SAMPLES).astype(int), 0, view.columns - 1)
    east = np.radians(lon - VIEW_LON) * EARTH * math.cos(math.radians(VIEW_LAT))
    away = np.hypot(east, np.radians(lat - VIEW_LAT) * EARTH)
    ray = np.clip(np.searchsorted(view.distance, away) - 6, 0, None)
    hidden = np.maximum.accumulate(np.where(view.land, view.elevation, -1), 1)
    seen = to_units(hidden[column, ray]) < y + 0.4
    chosen = []
    for i in np.nonzero(lived_in & seen & (y > 0.6))[0]:
        if all((x[i] - a) ** 2 + ((y[i] - b) * 1.5) ** 2 > 2.6 for a, b in chosen):
            chosen.append((x[i], y[i]))
        if len(chosen) == 240:
            break
    return sorted(chosen)


# --- Across the Cape Flats --------------------------------------------------


def boland(tiles):
    """The far mountains to the east: a skyline and only their broadest faces."""
    terrain = median3(load_terrain(tiles, BOLAND))
    view = View(blur(terrain, 0.6), BOLAND, (FAR_START, FAR_END), FAR_DISTANCE)
    slopes = np.gradient(blur(terrain, 1.6), BOLAND.metres_per_cell)
    skyline, visible, turn, _ = view.cast(None, slopes)
    # The range runs on beyond both ends, so ease it down to the flats.
    x = (np.arange(view.columns) + 0.5) / SAMPLES
    ends = np.clip(np.minimum(x / 60, (x[-1] - x) / 70), 0, 1)
    skyline = skyline * (ends * ends * (3 - 2 * ends))
    up = (np.arange(ROWS) + 0.5)[:, None] / SAMPLES
    hidden = (up < 1.5) | (up > skyline + 2.5)
    turn = extend_up(masked_blur(turn, visible, 1.3 * SAMPLES, 2.2 * SAMPLES))
    shift = np.array([FAR_RIGHT - x[-1], 0])
    parts = {
        "east": shape(np.where(hidden, -1e3, -turn), 0.13, 26, 0.45),
        "west": shape(np.where(hidden | (turn < -1e2), -1e3, turn), 0.13, 26, 0.45),
    }
    line = outline(despike(skyline, 1.2), 0.3)
    print(f"{'boland':11} {len(line):4} skyline points, from {line[0] + shift}")
    body = dart_shape("skyline", [line + shift])
    for part, rings in parts.items():
        body += dart_shape(part, [ring + shift for ring in rings])
    return f"  static const boland = MassifTrace(\n{body}  );\n"


# --- Dart ------------------------------------------------------------------


def encode(points):
    """Tenths of a unit: an absolute start, then relative steps."""
    p = np.round(np.asarray(points) * 10).astype(int)
    keep = np.append(True, np.any(np.diff(p, axis=0) != 0, axis=1))
    p = p[keep]
    steps = np.vstack([p[:1], np.diff(p, axis=0)])
    return " ".join(f"{x},{y}" for x, y in steps)


def dart_string(text, indent):
    """A const string, wrapped into adjacent literals at 80 columns."""
    lines, line, room = [], "", 80 - indent - 3
    for word in text.split(" "):
        if line and len(line) + len(word) + 1 > room:
            lines.append(line + " ")
            line = word
        else:
            line = f"{line} {word}" if line else word
    lines.append(line)
    pad = " " * indent
    return "\n".join(f"{pad}'{part}'" for part in lines)


def dart_shape(name, rings):
    if not rings:
        return ""
    return f"    {name}:\n{dart_string(';'.join(encode(r) for r in rings), 8)},\n"


def generate(tiles):
    raw = load_terrain(tiles, PENINSULA)
    terrain = median3(raw)
    view = View(blur(terrain, 0.7))
    # Shapes come from broad faces, so read the slopes from a smoother surface.
    slopes = np.gradient(blur(terrain, 1.9), PENINSULA.metres_per_cell)
    cast = {name: view.cast(polygon, slopes) for name, polygon in MASSIFS.items()}

    up = (np.arange(ROWS) + 0.5)[:, None] / SAMPLES
    names, skylines = list(MASSIFS), {}
    layers = []
    for index, name in enumerate(names):
        skyline, visible, turn, slope = cast[name]
        if name in SUMMITS:
            skyline = sharpen(skyline, SUMMITS[name])
        # Nothing is traced far behind a nearer massif: it is never uncovered.
        cover = np.zeros(view.columns)
        for nearer in names[index + 1 :]:
            cover = np.maximum(cover, cast[nearer][0])
        hidden = (up < cover[None, :] - 9) | (up < 1.5) | (up > skyline + 2.5)
        # Crisp buttresses in the cliffs. On the slopes, only the broad ravines
        # that run downhill.
        fine = [masked_blur(f, visible, 0.45 * SAMPLES, 2.4 * SAMPLES) for f in (turn, slope)]
        broad = [masked_blur(f, visible, 1.9 * SAMPLES, 5.0 * SAMPLES) for f in (turn, slope)]
        steep = np.clip((broad[1] - 34) / 14, 0, 1)
        turn = extend_up(fine[0] * steep + broad[0] * (1 - steep))
        slope = extend_up(fine[1] * 0.5 + broad[1] * 0.5)
        turn_east = np.where(hidden, -1e3, -turn)
        turn_west = np.where(hidden | (turn < -1e2), -1e3, turn)
        first, second = TURN[name]
        parts = {
            "east": shape(turn_east, first, 44, 0.4),
            "eastSteep": shape(turn_east, second, 15, 0.32),
            "west": shape(turn_west, first, 44, 0.4),
            "westSteep": shape(turn_west, second, 15, 0.32),
        }
        if name in CLIFF_SLOPE:
            steepness = np.where(hidden, -1e3, slope)
            parts["cliff"] = shape(steepness, CLIFF_SLOPE[name], 70, 0.45)
        skylines[name] = skyline
        line = outline(despike(skyline, 0.8), 0.16)
        count = len(line) + sum(len(r) for rings in parts.values() for r in rings)
        print(f"{name:11} {len(line):4} skyline points, {count:5} in all")
        body = dart_shape("skyline", [line])
        body += "".join(dart_shape(part, rings) for part, rings in parts.items())
        layers.append(f"  static const {name} = MassifTrace(\n{body}  );\n")

    layers.insert(
        0,
        "  /// The mountains across the Cape Flats, for wide pictures. They are drawn\n"
        "  /// closer to Table Mountain than they stand.\n" + boland(tiles),
    )

    lights = city_lights(view, blur(terrain, 0.7))
    cable = [project(*station) for station in CABLEWAY]
    print(f"{len(lights)} lights, cableway {np.round(cable, 1).tolist()}")

    # The whole skyline in one line, for the loader and the empty states.
    whole = np.max([skylines[name] for name in names], 0)
    whole = despike(whole, 1)
    line, mark = outline(whole, 1.1), outline(whole, 9)
    print(f"{len(line)} points in the contour, {len(mark)} in the mark")

    width = (AZIMUTH_END - AZIMUTH_START) * UNITS_PER_DEGREE
    return f"""// Generated by tools/generate_table_mountain.py. Do not edit by hand.
//
// Table Mountain from Bloubergstrand, traced from public elevation data
// (Terrain Tiles on AWS; SRTM courtesy of USGS). Every shape is a list of
// "x,y" pairs in tenths of a unit: an absolute start followed by relative
// steps, with ";" between outlines. x runs from east to west (left to right,
// looking south) and y runs up from the horizon.

/// The outlines of one massif, as the generator encodes them.
class MassifTrace {{
  const MassifTrace({{
    required this.skyline,
    this.east = '',
    this.eastSteep = '',
    this.west = '',
    this.westSteep = '',
    this.cliff = '',
  }});

  final String skyline;

  /// Rock that turns towards the left of the picture, and its steeper part.
  final String east;
  final String eastSteep;

  /// Rock that turns towards the right of the picture, and its steeper part.
  final String west;
  final String westSteep;

  /// The sandstone band above the talus slopes.
  final String cliff;
}}

abstract final class MountainTrace {{
  /// The width of the panorama and the scale that maps a bearing to x.
  static const double width = {width:.0f};
  static const double firstBearing = {AZIMUTH_START:.0f};
  static const double unitsPerDegree = {UNITS_PER_DEGREE:.0f};

  /// The two stations of the cableway: x, y, x, y in units.
  static const cableway = <double>[{', '.join(f'{v:.1f}' for p in cable for v in p)}];

{chr(10).join(layers)}
  /// Streets in the city bowl, lit after dusk.
  static const cityLights =
{dart_string(encode(lights), 6)};

  /// The whole skyline in one clean line, for small sizes.
  static const contour =
{dart_string(encode(line), 6)};

  /// The same line with only its landmarks left, for the size of an icon.
  static const mark =
{dart_string(encode(mark), 6)};
}}
"""


def main():
    here = pathlib.Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("tiles", type=pathlib.Path, help="cache of elevation tiles")
    parser.add_argument(
        "--out",
        type=pathlib.Path,
        default=here / "lib/ui/landscape/mountain_trace.dart",
    )
    arguments = parser.parse_args()
    source = generate(arguments.tiles)
    arguments.out.write_text(source)
    print(f"{arguments.out}: {len(source) / 1024:.0f} KB")


if __name__ == "__main__":
    main()
