"""Pack the short dialogue gestures and their Godot SpriteFrames from the approved paintings."""

from pathlib import Path

import numpy as np
from PIL import Image


HERE = Path(__file__).resolve().parent
STORY = HERE.parents[2] / "assets/art/story"
OUTPUT = STORY / "portrait_animations"
CELL = 512

# Resting figure, raised gesture, breakdown sheet and its cells, then exposure in 60 Hz ticks.
ACTIONS = {
    "traveler_guard": ("travelers", 0, "traveler_gestures", 2, "traveler_guard", (0, 1), (4, 4, 5, 1)),
    "pole_bar": ("townsfolk", 1, "road_gestures", 0, "road_dialogue", (0,), (5, 6, 1)),
    "chief_beckon": ("townsfolk", 2, "road_gestures", 1, "road_dialogue", (1,), (6, 7, 1)),
    "night_shopkeeper_whisper": ("harbour_folk", 2, "road_gestures", 2, "road_dialogue", (2,), (6, 8, 1)),
    "driver_rope": ("townsfolk", 5, "road_gestures", 3, "road_dialogue", (3,), (6, 8, 1)),
    "shop_cake": ("townsfolk", 3, "road_gestures", 4, "village_dialogue", (0,), (5, 7, 1)),
    "shore_neighbor_call": ("harbour_folk", 1, "road_gestures", 5, "village_dialogue", (1,), (5, 6, 1)),
    "steward_dispatch": ("townsfolk", 4, "village_gestures", 4, "village_dialogue", (2,), (6, 7, 1)),
    "traveler_map": ("travelers", 0, "traveler_gestures", 4, "village_dialogue", (3,), (6, 8, 1)),
}


def cell(path, index, columns):
    with Image.open(path) as sheet:
        side = sheet.width // columns
        x, y = index % columns * side, index // columns * side
        return sheet.crop((x, y, x + side, y + side)).convert("RGBA")


def size_to(image, scale):
    return image.resize((round(image.width * scale), round(image.height * scale)), Image.Resampling.LANCZOS)


def marks(drawing, action):
    alpha = np.asarray(drawing.getchannel("A"))
    ink = alpha >= 176
    # Her raised hand clears the crown on the finishing pose.
    crown_region = ink[:, drawing.width // 3:] if action == "shore_neighbor_call" else ink
    solid_run = b"\x01" * max(4, round(drawing.width * .008))
    crown = next(y for y, row in enumerate(crown_region) if solid_run in row.tobytes())
    sole = next(y for y in range(drawing.height - 1, -1, -1) if solid_run in ink[y].tobytes())
    band = .075 if action == "steward_dispatch" else .067
    boots = np.flatnonzero(ink[sole - round((sole - crown) * band):sole + 1].any(0))
    return crown, sole, (int(boots[0]) + int(boots[-1])) / 2


def robe_tone(drawing, crown, sole):
    height = sole - crown
    cloth = np.asarray(drawing)[crown + round(.24 * height):crown + round(.73 * height)]
    value = cloth[:, :, :3] @ np.array([.2126, .7152, .0722])
    return np.median(value[(cloth[:, :, 3] > 230) & (value > 35) & (value < 224)])


def resource(action, anchors, ticks):
    lines = ['[gd_resource type="SpriteFrames" format=3]', '',
             f'[ext_resource type="Texture2D" path="res://assets/art/story/portrait_animations/{action}.png" id="1"]']
    exposures = []
    for i, ((x, y), duration) in enumerate(zip(anchors, ticks, strict=True)):
        lines.extend(['', f'[sub_resource type="AtlasTexture" id="Cel_{i}"]', 'atlas = ExtResource("1")',
                      f'region = Rect2({i * CELL + 1}, 1, 510, 510)', 'filter_clip = true',
                      f'metadata/standing_anchor = Vector2({x:.6f}, {y:.6f})', f'metadata/foot_x = {x:.6f}'])
        exposures.append(f'  {{"duration": {duration:.1f}, "texture": SubResource("Cel_{i}")}}')
    lines.extend(['', '[resource]', 'animations = [{', '"frames": [', ',\n'.join(exposures),
                  '],', '"loop": false,', '"name": &"default",', '"speed": 60.0', '}]'])
    (OUTPUT / f"{action}.tres").write_text("\n".join(lines) + "\n", encoding="utf-8")


def pack(action, rest_sheet, rest_index, gesture_sheet, gesture_index, middle_sheet, middle_indices, ticks):
    rest = cell(STORY / f"{rest_sheet}.png", rest_index, 3)
    if rest.width != CELL:
        rest = size_to(rest, CELL / rest.width)
    finish = cell(STORY / f"{gesture_sheet}.png", gesture_index, 3)
    rest_top, rest_sole, _ = marks(rest, action)
    end_top, end_sole, _ = marks(finish, action)
    rest_tone = robe_tone(rest, rest_top, rest_sole)
    end_tone = robe_tone(finish, end_top, end_sole)
    floor = max(rest_sole, end_sole)
    keys = [rest]
    middle_path = HERE / "portrait-sources" / f"{middle_sheet}_breakdowns.png"
    for i, source_index in enumerate(middle_indices):
        drawing = cell(middle_path, source_index, 2)
        crown, sole, _ = marks(drawing, action)
        weight = .65 if len(middle_indices) == 1 else (.40, .76)[i]
        height = (1 - weight) * (rest_sole - rest_top) + weight * (end_sole - end_top)
        # Balance the fabric between the two approved plates; retain black ink and paper whites.
        progress = (i + 1) / (len(middle_indices) + 1)
        tone = (1 - progress) * rest_tone + progress * end_tone
        stops = [0, 28, robe_tone(drawing, crown, sole), 230, 255]
        lut = np.rint(np.interp(np.arange(256), stops, [0, 28, tone, 230, 255])).astype(np.uint8)
        color = np.array(drawing)
        color[:, :, :3] = lut[color[:, :, :3]]
        keys.append(size_to(Image.fromarray(color), height / (sole - crown)))
    keys.append(finish)
    strip = Image.new("RGBA", (CELL * len(keys), CELL))
    anchors = []
    for i, art in enumerate(keys):
        rgba = np.array(art)
        rgba[rgba[:, :, 3] < 9] = 0
        if i in (0, len(keys) - 1):
            # The original stills also exclude their one-pixel sheet gutter.
            rgba[[0, -1], :] = 0
            rgba[:, [0, -1]] = 0
        art = Image.fromarray(rgba)
        _, sole, foot = marks(art, action)
        left, top, right, bottom = art.getbbox()
        dx = max(2 - left, min(CELL - 2 - right, round(CELL / 2 - foot)))
        dy = max(1 - top, min(CELL - 1 - bottom, floor - sole))
        bounds = (left + dx, top + dy, right + dx, bottom + dy)
        assert min(bounds[:2]) >= 1 and max(bounds[2:]) <= CELL - 1, (action, i, bounds)
        frame = Image.new("RGBA", (CELL, CELL))
        frame.paste(art, (dx, dy))
        strip.paste(frame, (i * CELL, 0))
        anchors.append(((foot + dx - .5) / (CELL - 2), (sole + dy - .5) / (CELL - 2)))
    strip.save(OUTPUT / f"{action}.png")
    resource(action, anchors, ticks)


if __name__ == "__main__":
    for name, settings in ACTIONS.items():
        pack(name, *settings)
