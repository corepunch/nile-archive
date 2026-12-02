#!/usr/bin/env python3
"""Export Tinsel Fair's App Store gallery from the game's 6.9-inch captures."""
import argparse
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont, ImageOps

GAME = Path(__file__).resolve().parents[1]
ROOT = GAME.parents[1]
SIZE = (1320, 2868)
DISPLAY = GAME / "data/common/fonts/LilitaOne-Regular.ttf"
BODY = ROOT / "engine/data/common/fonts/NotoSans-Bold.ttf"
SCENES = (
    ("01-build-a-christmas-market", "app-store-iphone-01-bellmere-square",
     "Build a\nChristmas market", "", "#1d314d", "#ffd38a"),
    ("02-match-to-gather-resources", "app-store-iphone-02-line-gem-combo",
     "Match 3 to gather\nresources", "Tokens, treats & materials", "#173b37", "#f7d697"),
    ("03-meet-noelle", "app-store-tinsel-cast",
     "Meet Noelle\nand her neighbors", "", "#482b44", "#ffd3bd"),
    ("04-spend-what-you-earn", "app-store-tinsel-build",
     "Spend what\nyou earn", "20 projects across the full campaign", "#443347", "#ffcb84"),
    ("05-play-winter-puzzles", "app-store-iphone-05-rainbow-spark",
     "Play 100\nwinter puzzles", "20 free · unlock 80 with Full Campaign", "#26375c", "#e7d0ff"),
)


def rounded_mask(size, radius):
    mask = Image.new("L", size)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size[0] - 1, size[1] - 1),
                                          radius, fill=255)
    return mask


def background(menu, color):
    art = ImageOps.fit(menu, SIZE, Image.Resampling.LANCZOS)
    art = art.filter(ImageFilter.GaussianBlur(24))
    return Image.blend(Image.new("RGB", SIZE, color), art, .18).convert("RGBA")


def caption(canvas, heading, detail, accent):
    draw = ImageDraw.Draw(canvas)
    lines = heading.splitlines()
    size = 148
    title = ImageFont.truetype(DISPLAY, size)
    while max(draw.textlength(line, font=title) for line in lines) > 1140:
        size -= 2
        title = ImageFont.truetype(DISPLAY, size)
    top = 88 if detail else 112
    for index, line in enumerate(lines):
        y = top + index * 138
        draw.text((660, y + 8), line, font=title, fill="#131327", anchor="mt",
                  stroke_width=3)
        draw.text((660, y), line, font=title, fill="#fff6e3" if index == 0 else accent,
                  anchor="mt")
    if detail:
        body = ImageFont.truetype(BODY, 48)
        draw.text((660, 382), detail, font=body, fill="#fff1df", anchor="mt")


def screenshot_frame(canvas, screenshot):
    width = 1060
    height = round(width * SIZE[1] / SIZE[0])
    x, y = (SIZE[0] - width) // 2, 490
    capture = screenshot.resize((width, height), Image.Resampling.LANCZOS)
    shadow = Image.new("RGBA", SIZE)
    ImageDraw.Draw(shadow).rounded_rectangle(
        (x - 15, y - 10, x + width + 15, y + height + 24), 55, fill="#0c0b22b8")
    canvas.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(28)))
    draw = ImageDraw.Draw(canvas)
    draw.rounded_rectangle((x - 7, y - 7, x + width + 6, y + height + 6),
                           54, fill="#dfb17a")
    canvas.paste(capture, (x, y), rounded_mask(capture.size, 47))


def characters(canvas):
    # Keep the actual dialogue and its controls visible below the story busts.
    sprites = GAME / "data/story/characters"
    for name, center, top, height in (
        ("theo", 280, 760, 720), ("agnes", 1030, 785, 715), ("noelle", 657, 649, 918),
    ):
        with Image.open(sprites / f"{name}.png") as source:
            portrait = source.convert("RGBA")
        portrait = portrait.crop(portrait.getbbox())
        portrait = portrait.resize((round(portrait.width * height / portrait.height), height),
                                   Image.Resampling.LANCZOS)
        fade = Image.new("L", (1, height), 255)
        fade.paste(Image.linear_gradient("L").rotate(180).resize((1, 180)), (0, height - 180))
        portrait.putalpha(ImageChops.multiply(portrait.getchannel("A"), fade.resize(portrait.size)))
        canvas.alpha_composite(portrait, (center - portrait.width // 2, top))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--captures", type=Path, default=ROOT / "build/shots/christmas-market")
    parser.add_argument("--output", type=Path, default=GAME / "docs/screenshots/app-store/tinsel-fair")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    with Image.open(GAME / "data/menu/lantern-lane.jpg") as source:
        menu = source.convert("RGB")
    for name, capture, heading, detail, color, accent in SCENES:
        with Image.open(args.captures / f"{capture}.png") as source:
            if source.size != SIZE:
                raise ValueError(f"{capture}: expected {SIZE}, got {source.size}")
            screenshot = source.convert("RGB")
        canvas = background(menu, color)
        caption(canvas, heading, detail, accent)
        screenshot_frame(canvas, screenshot)
        if capture == "app-store-tinsel-cast":
            characters(canvas)
        canvas.convert("RGB").save(args.output / f"{name}.jpg",
                                   quality=94, subsampling=0, optimize=True)


if __name__ == "__main__":
    main()
