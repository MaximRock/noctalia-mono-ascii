#!/usr/bin/env python3
"""Turn an image into monospaced ASCII art (PNG wallpaper and/or TXT).

Idea: split the picture into character cells, average each cell's brightness
and color, pick a glyph whose ink coverage matches that brightness, then draw
the glyphs with Pillow in the cell's color. The glyph ramp is sorted by real
rendered ink coverage for the chosen font instead of a hardcoded order.

Requires Pillow. On this NixOS setup run it with Pillow from nixpkgs, e.g.:

  nix build nixpkgs#python3Packages.pillow --no-link --print-out-paths
  PYTHONPATH=<out>/lib/python3.14/site-packages python3 tools/ascii_gen.py ...

(or install Pillow into the Python environment you use).
"""

from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path

try:
    from PIL import Image, ImageDraw, ImageFont, ImageOps
except ModuleNotFoundError as exc:  # pragma: no cover - environment hint
    sys.stderr.write(
        "error: Pillow is not importable "
        f"({exc}). Install Pillow or point PYTHONPATH at its site-packages.\n"
    )
    raise SystemExit(2)

DEFAULT_FONT = "DejaVu Sans Mono:style=Bold"
SIMPLE_CHARS = " .:-=+*#%@"
COMPLEX_CHARS = (
    " .'`^\",:;Il!i~+_-?][}{1)(|\\/tfjrxnuvczXYUJCLQ0OZmwqpdbkhao*#MW&8%B@$"
)


def resolve_font(spec: str) -> str:
    """Return a font file path from a path or an fc-match pattern."""
    path = Path(spec).expanduser()
    if path.is_file():
        return str(path)
    fc_match = shutil.which("fc-match")
    if fc_match:
        result = subprocess.run(
            [fc_match, "-f", "%{file}", spec],
            capture_output=True,
            text=True,
            check=False,
        )
        if result.returncode == 0 and result.stdout:
            candidate = result.stdout.strip().splitlines()[0]
            if Path(candidate).is_file():
                return candidate
    raise SystemExit(f"error: font not found: {spec!r} (pass --font /path/to/font.ttf)")


def parse_color(value: str) -> tuple[int, int, int]:
    text = value.strip().lstrip("#")
    if len(text) == 3:
        text = "".join(ch * 2 for ch in text)
    if len(text) != 6:
        raise argparse.ArgumentTypeError(f"expected #RRGGBB, got {value!r}")
    try:
        return tuple(int(text[i : i + 2], 16) for i in (0, 2, 4))  # type: ignore[return-value]
    except ValueError as exc:
        raise argparse.ArgumentTypeError(f"expected #RRGGBB, got {value!r}") from exc


def ink_coverage(char: str, font_path: str, font_size: int = 24) -> float:
    """Approximate how much of a glyph's box is painted."""
    if char == " ":
        return 0.0
    font = ImageFont.truetype(font_path, font_size)
    box = 48
    canvas = Image.new("L", (box, box), 0)
    draw = ImageDraw.Draw(canvas)
    draw.text((box / 2, box / 2), char, font=font, fill=255, anchor="mm")
    return sum(canvas.tobytes()) / (255.0 * box * box)


def build_ramp(charset: str, font_path: str) -> str:
    # Preserve order for equal coverage: space stays first.
    unique = list(dict.fromkeys(charset))
    ranked = sorted(unique, key=lambda ch: ink_coverage(ch, font_path))
    return "".join(ranked)


def load_source(path: Path) -> Image.Image:
    with Image.open(path) as raw:
        image = ImageOps.exif_transpose(raw)
        if image.mode in ("RGBA", "LA") or (image.mode == "P" and "transparency" in image.info):
            image = image.convert("RGBA")
            background = Image.new("RGBA", image.size, (0, 0, 0, 255))
            image = Image.alpha_composite(background, image)
        return image.convert("RGB")


def main() -> int:
    parser = argparse.ArgumentParser(description="Convert an image into ASCII art (PNG/TXT).")
    parser.add_argument("input", type=Path, help="input image (PNG, JPEG, ... supported by Pillow)")
    parser.add_argument("--out-png", type=Path, help="write ASCII art rendered to a PNG")
    parser.add_argument("--out-txt", type=Path, help="write ASCII art as a plain text file")
    parser.add_argument("--cols", type=int, default=200, help="number of character columns (default: 200)")
    parser.add_argument(
        "--width", type=int, help="output PNG width in pixels (default: source width)"
    )
    parser.add_argument(
        "--height", type=int, help="output PNG height in pixels (default: source height)"
    )
    parser.add_argument(
        "--mode", choices=("color", "mono"), default="color", help="color or monochrome output"
    )
    parser.add_argument(
        "--charset",
        choices=("simple", "complex"),
        default="complex",
        help="character ramp: simple (10 glyphs) or complex (70 glyphs)",
    )
    parser.add_argument(
        "--font",
        default=DEFAULT_FONT,
        help="font file or fontconfig pattern (default: DejaVu Sans Mono Bold)",
    )
    parser.add_argument(
        "--font-size",
        type=int,
        help="override font pixel size (default: computed from --cols and output width)",
    )
    parser.add_argument(
        "--bg", type=parse_color, default=parse_color("#05070a"), help="background color (#RRGGBB)"
    )
    parser.add_argument(
        "--fg", type=parse_color, default=parse_color("#e6e6e6"), help="foreground color for mono mode"
    )
    parser.add_argument(
        "--gain",
        type=float,
        default=1.25,
        help="brightness multiplier for cell colors in color mode (default: 1.25)",
    )
    parser.add_argument(
        "--invert",
        action="store_true",
        help="flip brightness mapping (bright pixels get sparse glyphs, for light backgrounds)",
    )
    parser.add_argument(
        "--max-side",
        type=int,
        help="only for --out-txt previews: cap the longest side of the text grid",
    )
    args = parser.parse_args()

    if not args.input.is_file():
        parser.error(f"input image not found: {args.input}")
    if not args.out_png and not args.out_txt:
        parser.error("nothing to write: pass --out-png and/or --out-txt")
    if args.cols < 1:
        parser.error("--cols must be >= 1")

    font_path = resolve_font(args.font)
    if args.font_size:
        font_size = max(1, args.font_size)
        font = ImageFont.truetype(font_path, font_size)
    else:
        font = ImageFont.truetype(font_path, 100)
        font_size = 0  # set after cell size is known

    source = load_source(args.input)
    src_w, src_h = source.size

    out_w = args.width or src_w
    out_h = args.height or src_h
    if out_w < 1 or out_h < 1:
        parser.error("--width/--height must be positive")

    cols = args.cols
    if args.max_side:
        grid_cols = cols
        grid_rows = max(
            1,
            round(cols * (src_h / src_w) * (font.getlength("M") / 100.0)),
        )
        longest = max(grid_cols, grid_rows)
        if longest > args.max_side:
            cols = max(1, round(cols * args.max_side / longest))

    if args.font_size:
        advance_ratio = ImageFont.truetype(font_path, 100).getlength("M") / 100.0
    else:
        advance_ratio = font.getlength("M") / 100.0

    # Cell aspect (height / width) follows the font's own glyph aspect.
    cell_aspect = 1.0 / advance_ratio if advance_ratio > 0 else 2.0
    rows = max(1, round(cols * (src_h / src_w) / cell_aspect))

    if not args.font_size:
        cell_w = out_w / cols
        cell_h = out_h / rows
        # Fit the font into the taller cell, then verify width.
        font_size = max(1, round(cell_h * 0.92))
        font = ImageFont.truetype(font_path, font_size)
        if font.getlength("M") > cell_w:
            font_size = max(1, int(cell_w / advance_ratio))
            font = ImageFont.truetype(font_path, font_size)

    ramp = build_ramp(
        SIMPLE_CHARS if args.charset == "simple" else COMPLEX_CHARS, font_path
    )

    small = source.resize((cols, rows), Image.Resampling.BOX)
    pixels = small.load()
    cells = [[pixels[x, y] for x in range(cols)] for y in range(rows)]

    chars: list[list[str]] = []
    for y in range(rows):
        line = []
        for x in range(cols):
            r, g, b = cells[y][x]
            lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
            frac = lum / 255.0
            if args.invert:
                frac = 1.0 - frac
            index = min(len(ramp) - 1, int(frac * len(ramp)))
            line.append(ramp[index])
        chars.append(line)

    if args.out_txt:
        args.out_txt.parent.mkdir(parents=True, exist_ok=True)
        with args.out_txt.open("w", encoding="utf-8") as fh:
            for line in chars:
                fh.write("".join(line).rstrip() + "\n")

    if args.out_png:
        args.out_png.parent.mkdir(parents=True, exist_ok=True)
        canvas = Image.new("RGB", (out_w, out_h), args.bg)
        draw = ImageDraw.Draw(canvas)
        cell_w = out_w / cols
        cell_h = out_h / rows
        for y in range(rows):
            cy = (y + 0.5) * cell_h
            for x in range(cols):
                ch = chars[y][x]
                if ch == " ":
                    continue
                cx = (x + 0.5) * cell_w
                if args.mode == "mono":
                    color = args.fg
                else:
                    r, g, b = cells[y][x]
                    color = (
                        min(255, round(r * args.gain)),
                        min(255, round(g * args.gain)),
                        min(255, round(b * args.gain)),
                    )
                draw.text((cx, cy), ch, font=font, fill=color, anchor="mm")
        canvas.save(args.out_png)

    print(
        f"input: {src_w}x{src_h}  grid: {cols}x{rows}  "
        f"font: {Path(font_path).name} {font_size}px  ramp: {len(ramp)} glyphs"
    )
    if args.out_png:
        print(f"png: {args.out_png} ({out_w}x{out_h})")
    if args.out_txt:
        print(f"txt: {args.out_txt} ({cols}x{rows})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
