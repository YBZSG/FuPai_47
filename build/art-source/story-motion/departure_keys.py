"""Register the opening stance and two alternating steps of the traveler's exit."""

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
    passing = drawings("traveler_depart_recovery.png", 3, (0,))
    alternate = drawings("traveler_depart_alternate.png", 3, (0, 1, 2))
    keys = gait + passing + alternate
    sheet = Image.new("RGBA", (3 * CELL, 3 * CELL))
    feet, hips, travels, edges = [], [], [], []
    first_toe = 202
    for i, art in enumerate(keys):
        if i >= len(gait):
            top, sole = body_bounds(np.asarray(art.getchannel("A")) >= 176)
            scale = 437 / (sole - top)
            art = art.resize((round(art.width * scale), round(art.height * scale)), Image.Resampling.LANCZOS)
        # Remove the almost transparent export noise outside the painted silhouettes.
        rgba = np.array(art)
        rgba[rgba[:, :, 3] < 9] = 0
        ink = rgba[:, :, 3] >= 176
        top, sole = body_bounds(ink)
        face = rgba[top+42:top+82, :, :3][ink[top+42:top+82]]
        shade = np.percentile(face, 10, axis=0)
        if i == 4:
            reference_shade = shade
        if i > 4:
            # Match the facial ink exposure across sources while retaining the separate hair values.
            for ch in range(3):
                lut = np.rint(np.interp(np.arange(256), [0, shade[ch], 108, 255],
                                        [0, reference_shade[ch], 108, 255])).astype(np.uint8)
                rgba[:, :, ch] = lut[rgba[:, :, ch]]
        art = Image.fromarray(rgba)
        toes = np.flatnonzero(ink[sole - 12:sole + 1].any(0))
        if i <= 3:
            dx = first_toe - toes[toes < 300][-1]
        elif i in (4, 8):
            split = 350 if i == 4 else 245
            heel = split + np.flatnonzero(ink[sole - 8:sole + 1, split:].any(0))[0]
            dx = landed_heel - heel
            planted_toe = dx + toes[-1]
        else:
            support = toes[toes < 220][-1] if i == 7 else toes[-1]
            dx = planted_toe - support
        if i in (3, 7):
            split = 350 if i == 3 else 245
            landed_heel = dx + split + np.flatnonzero(ink[sole - 8:sole + 1, split:].any(0))[0]
        dy = FLOOR - sole
        left, upper, right, lower = art.getbbox()
        pack_x = round((CELL - left - right) * .5)
        assert 1 < left + pack_x and right + pack_x < CELL - 1 and 1 < upper + dy and lower + dy < CELL - 1
        frame = Image.new("RGBA", (CELL, CELL))
        frame.paste(art, (pack_x, int(dy)))
        sheet.paste(frame, (i % 3 * CELL, i // 3 * CELL))
        boots = np.flatnonzero(ink[sole - round((sole - top) * .067):sole + 1].any(0))
        feet.append(atlas_coord(pack_x + (boots[0] + boots[-1]) / 2))
        hips.append(atlas_coord(pack_x + hip_center(ink, top, sole)))
        if i == 0:
            origin = dx - pack_x
        travels.append(round(float(dx - pack_x - origin) / (CELL - 2), 6))
        # Outer pixel edges, including the translucent scarf tips, in Godot's trimmed texture.
        edges.append([round((pack_x + left - 1) / 510, 6), round((pack_x + right - 1) / 510, 6)])

    target = ROOT / "assets/art/story/portrait_animations/traveler_depart"
    sheet.save(target.with_suffix(".png"))
    stride = round(float(planted_toe - first_toe) / (CELL - 2), 6)
    registration = {
        "anchor_x": hips[0],
        "key_sole_y": [atlas_coord(FLOOR)] * len(keys),
        "key_foot_x": feet,
        "key_planted_x": travels,
        "key_hip_x": hips,
        "ink_edges": edges,
        "stride_x": stride,
    }
    (ROOT / "data/story/traveler_departure.json").write_text(
        json.dumps(registration, indent=2) + "\n", encoding="utf-8")
    ticks = (3, 4, 4, 4, 5, 5, 5, 5, 4)
    text = ['[gd_resource type="SpriteFrames" format=3]', '',
            '[ext_resource type="Texture2D" path="res://assets/art/story/portrait_animations/traveler_depart.png" id="1"]']
    for i, (foot, travel, edge) in enumerate(zip(feet, travels, edges, strict=True)):
        text.extend(['', f'[sub_resource type="AtlasTexture" id="Cel_{i}"]', 'atlas = ExtResource("1")',
                     f'region = Rect2({CELL*(i%3)+1}, {CELL*(i//3)+1}, 510, 510)', 'filter_clip = true',
                     f'metadata/standing_anchor = Vector2({hips[0]}, {atlas_coord(FLOOR)})',
                     f'metadata/foot_x = {foot}', f'metadata/planted_x = {travel}',
                     f'metadata/ink_edges = Vector2({edge[0]}, {edge[1]})'])
    text.extend(['', '[resource]', f'metadata/stride_x = {stride}'])
    animations = []
    for name, start, loop in [('default', 0, 'false'), ('walk', 1, 'true')]:
        frames = [f'  {{"duration": {ticks[i]:.1f}, "texture": SubResource("Cel_{i}")}}' for i in range(start, len(keys))]
        animations.append('{"frames": [\n' + ',\n'.join(frames) + f'\n], "loop": {loop}, "name": &"{name}", "speed": 60.0}}')
    text.append('animations = [' + ',\n'.join(animations) + ']')
    target.with_suffix(".tres").write_text("\n".join(text) + "\n", encoding="utf-8")


if __name__ == "__main__":
    paint()
