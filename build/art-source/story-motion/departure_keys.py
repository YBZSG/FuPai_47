"""Register eight right-facing departure drawings to the same bridge floor."""

import json
import re
from pathlib import Path

import numpy as np
from PIL import Image


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SOURCES = HERE / "portrait-sources"
CELL = 512
FLOOR = 482


def drawings(filename, count, indices):
    with Image.open(SOURCES / filename) as sheet:
        width = sheet.width // count
        return [sheet.crop((i * width, 0, (i + 1) * width, sheet.height)).convert("RGBA")
                for i in indices]


def body_bounds(ink):
    rows = [y for y, row in enumerate(ink) if b"\x01" * 4 in row.tobytes()]
    return rows[0], rows[-1]


def hip_center(ink, top, sole):
    height = sole - top
    centers = []
    for row in ink[top + round(height * .51):top + round(height * .69)]:
        robe = max(re.finditer(b"\x01+", row.tobytes()), key=lambda run: run.end() - run.start())
        centers.append((robe.start() + robe.end() - 1) / 2)
    return float(np.median(centers))


def atlas_coord(pixel):
    # The game's AtlasTexture trims one pixel from both sides of a cell.
    return round((float(pixel) - .5) / (CELL - 2), 6)


def paint():
    gait = drawings("traveler_depart_forward.png", 8, (2, 4, 5, 6, 7))
    recovery = drawings("traveler_depart_recovery.png", 3, (0, 1, 2))
    sheet = Image.new("RGBA", (8 * CELL, CELL))
    feet, hips = [], []
    for i, art in enumerate(gait + recovery):
        if i >= len(gait):
            top, sole = body_bounds(np.asarray(art.getchannel("A")) >= 176)
            scale = 437 / (sole - top)
            art = art.resize((round(art.width * scale), round(art.height * scale)), Image.Resampling.LANCZOS)
        # Remove the almost transparent export noise outside the painted silhouettes.
        rgba = np.array(art)
        rgba[rgba[:, :, 3] < 9] = 0
        art = Image.fromarray(rgba)
        ink = rgba[:, :, 3] >= 176
        top, sole = body_bounds(ink)
        toes = np.flatnonzero(ink[sole - 12:sole + 1].any(0))
        if i <= 3:
            # The standing boot stays put until the other heel lands across it.
            dx = 202 - toes[toes < 300][-1]
        if i in (3, 4):
            heel = 350 + np.flatnonzero(ink[sole - 8:sole + 1, 350:].any(0))[0]
            if i == 3:
                landed_heel = dx + heel
            else:
                dx = landed_heel - heel
                planted_toe = dx + toes[-1]
        if i >= 5:
            dx = planted_toe - toes[-1]
        dy = FLOOR - sole
        left, upper, right, lower = art.getbbox()
        assert 1 < left + dx and right + dx < CELL - 1 and 1 < upper + dy and lower + dy < CELL - 1
        frame = Image.new("RGBA", (CELL, CELL))
        frame.paste(art, (int(dx), int(dy)))
        sheet.paste(frame, (i * CELL, 0))
        boots = np.flatnonzero(ink[sole - round((sole - top) * .067):sole + 1].any(0))
        feet.append(atlas_coord(dx + (boots[0] + boots[-1]) / 2))
        hips.append(atlas_coord(dx + hip_center(ink, top, sole)))

    sheet.save(ROOT / "assets/art/story/portrait_animations/traveler_depart.png")
    registration = {
        "anchor_x": hips[0],
        "key_sole_y": [atlas_coord(FLOOR)] * 8,
        "key_foot_x": feet,
        "key_planted_x": [0] * 8,
        "key_hip_x": hips,
    }
    (ROOT / "data/story/traveler_departure.json").write_text(
        json.dumps(registration, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    paint()
