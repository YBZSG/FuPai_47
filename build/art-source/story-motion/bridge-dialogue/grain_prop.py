from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

GAME = Path(__file__).resolve().parents[4]


def floor_grain():
    art = GAME / "assets/art/story/portrait_animations/traveler_grain.png"
    with Image.open(art) as sheet:
        frame = sheet.crop((0, 0, 512, 512)).convert("RGBA")
    # The traveler's gloved fingers cross the top-left corner of the bounding box.
    mask = Image.new("L", frame.size)
    ImageDraw.Draw(mask).polygon([
        (336, 404), (344, 400), (356, 397), (384, 399), (384, 490), (307, 490),
        (307, 444), (319, 434), (321, 431), (326, 430), (328, 426), (334, 423),
        (336, 420), (335, 417), (336, 413),
    ], fill=255)
    frame.putalpha(ImageChops.multiply(frame.getchannel("A"), mask))
    return frame


if __name__ == "__main__":
    # Keep the original drawing's coordinate system and the same one-pixel atlas gutter.
    target = GAME / "assets/art/story/bridge_film/grain_rest.png"
    masked = floor_grain().crop((1, 1, 511, 511))
    clean = Image.new("RGBA", masked.size)
    clean.alpha_composite(masked)
    clean.save(target, optimize=True)
