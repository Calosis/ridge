"""Makes the fonts of the iPhone widgets from the variable fonts in assets/fonts.

A widget extension may use very little memory and gets no fonts from Flutter,
so it carries three small fonts of one weight each. They have the letters and
the line heights that Ridge uses, and names of their own.

Needs fontTools. Run it from the project folder:

    python3 tools/generate_ios_widget_fonts.py
"""

from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

SOURCE = Path("assets/fonts")
TARGET = Path("ios/RidgeWidgets/Fonts")

# Latin letters, accents, punctuation, currency, arrows and signs.
LETTERS = [
    *range(0x20, 0x250), *range(0x2B0, 0x370), *range(0x1E00, 0x1F00),
    *range(0x2000, 0x2070), *range(0x20A0, 0x20C0), *range(0x2100, 0x2150),
    *range(0x2190, 0x2300),
]  # fmt: skip

# Source, its axes, family, style, weight, room above and below the line.
FONTS = [
    ("Literata", {"wght": 600, "opsz": 40}, "Ridge Serif", "SemiBold", 600, 920, 260),
    ("HankenGrotesk", {"wght": 400}, "Ridge Sans", "Regular", 400, 930, 250),
    ("HankenGrotesk", {"wght": 600}, "Ridge Sans", "SemiBold", 600, 930, 250),
]


def make(source, axes, family, style, weight, above, below):
    font = instancer.instantiateVariableFont(TTFont(SOURCE / f"{source}.ttf"), axes)

    lines, os2 = font["hhea"], font["OS/2"]
    lines.ascent = os2.sTypoAscender = above
    lines.descent = os2.sTypoDescender = -below
    lines.lineGap = os2.sTypoLineGap = 0
    os2.usWeightClass = weight

    # The licence travels with the font. The name does not: a changed font may
    # not use a reserved one.
    names = font["name"]
    keep = {i: str(names.getName(i, 3, 1, 0x409) or "") for i in (0, 13, 14)}
    for record in list(names.names):
        names.removeNames(nameID=record.nameID)
    postscript = f"{family.replace(' ', '')}-{style}"
    for number, text in {
        0: keep[0],
        1: family if weight == 400 else f"{family} {style}",
        2: "Regular",
        3: f"Ridge;{postscript}",
        4: f"{family} {style}",
        5: "Version 1.000",
        6: postscript,
        10: f"{source} by its authors, set to one weight and with less room "
        "between lines, for the widgets of Ridge.",
        13: keep[13],
        14: keep[14] or "https://scripts.sil.org/OFL",
        16: family,
        17: style,
    }.items():
        names.setName(text, number, 3, 1, 0x409)

    for table in ("STAT", "DSIG", "MVAR", "HVAR", "avar"):
        if table in font:
            del font[table]
    options = subset.Options()
    options.layout_features = ["*"]
    options.name_IDs = ["*"]
    options.notdef_outline = True
    options.hinting = False
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=LETTERS)
    subsetter.subset(font)

    path = TARGET / f"{postscript}.ttf"
    font.save(path)
    print(path, path.stat().st_size)


if __name__ == "__main__":
    TARGET.mkdir(parents=True, exist_ok=True)
    for font in FONTS:
        make(*font)
