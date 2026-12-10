#!/usr/bin/env python3
"""Build sf_pro_clock.ttf from Apple's variable SF-Pro.ttf.

Keeps only printable ASCII (the clock digits and the city code / offset
labels), pins the optical size to Display (28) and keeps the weight
(1-1000) and width (30-100) axes. The family is renamed "SF Pro Clock" so an
installed SF Pro without a width axis can't be picked in its place.

SF-Pro.ttf comes from Apple's SF Pro download (SF-Pro-Fonts.dmg -> .pkg ->
Payload -> Library/Fonts/SF-Pro.ttf). It needs the width axis, which Apple's
SF Pro has had since 2022 (version 19 or later).

    python3 -m pip install fonttools
    python3 make_clock_font.py /path/to/SF-Pro.ttf sf_pro_clock.ttf
"""
import sys

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

FAMILY = "SF Pro Clock"


def main(src, dst):
    font = TTFont(src)
    axes = {a.axisTag for a in font["fvar"].axes}
    if "wdth" not in axes:
        sys.exit("This SF-Pro.ttf has no width axis; use a newer download.")

    opts = subset.Options()
    opts.layout_features = ["tnum", "pnum", "case"]
    opts.name_IDs = ["*"]
    opts.name_languages = ["*"]
    opts.notdef_outline = True
    sub = subset.Subsetter(opts)
    sub.populate(unicodes=list(range(0x20, 0x7F)))  # printable ASCII
    sub.subset(font)

    font = instancer.instantiateVariableFont(
        font, {"opsz": 28, "wdth": (30, 100), "wght": (1, 1000)})

    for rec in font["name"].names:
        if rec.nameID in (1, 4, 16, 21):
            rec.string = FAMILY
        elif rec.nameID == 6:
            rec.string = FAMILY.replace(" ", "")
    font.save(dst)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
