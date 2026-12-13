"""Refresh the shipped Noto Sans SC subset without dropping old save text.

Run with Python and fonttools, passing the full NotoSansSC-Regular.otf 2.004
from noto-cjk/Sans/SubsetOTF/SC. The OFL notice ships in assets/fonts.
"""
import argparse
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "assets/fonts/NotoSansSC-Regular-Subset.otf"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    args = parser.parse_args()
    with TTFont(OUTPUT) as previous:
        codepoints = set(previous.getBestCmap())
    for folder in ("scripts", "scenes"):
        for path in (ROOT / folder).rglob("*"):
            if path.suffix in (".gd", ".tscn"):
                codepoints.update(map(ord, path.read_text(encoding="utf-8")))
    with TTFont(args.source, recalcTimestamp=False) as font:
        available = set(font.getBestCmap())
        missing = [chr(c) for c in sorted(codepoints - available) if 0x4E00 <= c <= 0x9FFF]
        if missing:
            raise ValueError("Missing characters: " + "".join(missing))
        builder = subset.Subsetter()
        builder.populate(unicodes=codepoints & available)
        builder.subset(font)
        font.save(OUTPUT)


if __name__ == "__main__":
    main()
