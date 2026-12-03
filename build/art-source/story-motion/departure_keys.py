"""Register the messenger's full-body turn and outward step on the bridge planks."""

import argparse
import json
import re
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
SOURCES = HERE / "portrait-sources"
SIDE = 512
HIP_BY_FRAME = {0: 296, 16: 296, 20: 296, 26: 294, 32: 293, 48: 288, 56: 286,
                64: 284, 80: 281, 88: 234, 96: 170, 112: 170}


def cell(strip, index, count):
    return strip.crop((round(strip.width * index / count), 0,
                       round(strip.width * (index + 1) / count), strip.height))


def registered(image, hip_x, height=None):
    alpha = np.asarray(image.getchannel("A"))
    rows = np.flatnonzero((alpha > 175).sum(1) >= 4)
    top, sole = int(rows[0]), int(rows[-1])
    if height is not None:
        scale = height / (sole - top)
        image = image.resize((round(image.width * scale), round(image.height * scale)), Image.Resampling.LANCZOS)
        return registered(image, hip_x)
    torso = []
    for y in range(top + round((sole - top) * .51), top + round((sole - top) * .69)):
        runs = list(re.finditer(b"\x01+", (alpha[y] > 175).tobytes()))
        span = max(runs, key=lambda run: run.end() - run.start())
        torso.append((span.start() + span.end() - 1) / 2)
    frame = Image.new("RGBA", (SIDE, SIDE))
    frame.paste(image, (round(hip_x - np.median(torso)), 482 - sole))
    return frame


def paint():
    walk = Image.open(SOURCES / "traveler_depart_forward.png").convert("RGBA")
    turn = Image.open(SOURCES / "traveler_turn_away.png").convert("RGBA")
    # He reads the tracks facing his companion, turns over his shoulder, then travels stage left.
    keys = [registered(cell(walk, i, 8), HIP_BY_FRAME[i * 16]) for i in (0, 1)]
    for index, height in enumerate((438, 440, 441)):
        keys.append(registered(cell(turn, index, 3), HIP_BY_FRAME[len(keys) * 16], height))
    for index in (4, 6, 7):
        outward = cell(walk, index, 8).transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        keys.append(registered(outward, HIP_BY_FRAME[len(keys) * 16]))
    sheet = Image.new("RGBA", (SIDE * len(keys), SIDE))
    for index, key in enumerate(keys):
        sheet.paste(key, (index * SIDE, 0))
    sheet.save(HERE.parents[2] / "assets/art/story/portrait_animations/traveler_depart.png")


def breakdowns(keys):
    """The cap, the scarf and the passing boot each need a drawing between silhouettes."""
    walk = Image.open(SOURCES / "traveler_depart_forward.png").convert("RGBA")
    turn = Image.open(SOURCES / "traveler_turn_inbetweens.png").convert("RGBA")
    poses = [(i * 16, image, HIP_BY_FRAME[i * 16]) for i, image in enumerate(keys)]
    for i, art, height in [
        (20, cell(walk, 3, 8), None),
        (26, cell(turn, 0, 2), 438),
        (56, cell(turn, 1, 2), 440),
        (88, cell(walk, 5, 8).transpose(Image.Transpose.FLIP_LEFT_RIGHT), None),
    ]:
        x = HIP_BY_FRAME[i]
        poses.append((i, registered(art, x, height), x))
    return sorted(poses, key=lambda drawing: drawing[0])


def measure(sheet, count, columns):
    side = sheet.width // columns
    rows = []
    for i in range(count):
        x, y = (i % columns) * side, (i // columns) * side
        alpha = np.asarray(sheet.crop((x, y, x + side, y + side)).getchannel("A"))
        opaque = alpha >= 176
        y = next(y for y in range(side - 1, 0, -1) if b"\x01"*max(3, round(side*.008)) in opaque[y].tobytes())
        height = y - np.flatnonzero(opaque.any(1))[0]
        feet = np.flatnonzero(opaque[y-round(height*.067):y+1].any(0))
        toes = np.flatnonzero(opaque[y-round(height*.032):y+1].any(0))
        rows.append(((y-.5)/(side-2), ((feet[0]+feet[-1])/2-.5)/(side-2),
                     toes[0]/(side-2), toes[-1]/(side-2), feet[-1]/(side-2)))
    return np.array(rows)


def register_motion(atlas):
    root = HERE.parents[2]
    dense = measure(Image.open(atlas).convert("RGBA"), 113, 11)
    keys = measure(Image.open(root/"assets/art/story/portrait_animations/traveler_depart.png").convert("RGBA"), 8, 8)
    planted = np.zeros(113)
    # The boot nearest the porter holds the reading pose. Weight passes to the outer boot
    # on the turn, to the following boot at the passing pose, then onto the leading heel.
    for start, end, contact in [(0, 48, 3), (48, 84, 2), (84, 96, 4), (96, 112, 2)]:
        planted[start:end+1] = planted[start] + dense[start,contact] - dense[start:end+1,contact]
    hips = np.interp(np.arange(113), list(HIP_BY_FRAME), list(HIP_BY_FRAME.values())) / SIDE
    motion = {"sole_y": dense[:, 0], "foot_x": dense[:, 1], "key_sole_y": keys[:, 0],
              "key_foot_x": keys[:, 1], "planted_x": planted, "hip_x": hips}
    dest = root/"data/story/traveler_departure.json"
    dest.write_text(json.dumps({key: values.round(6).tolist() for key, values in motion.items()},
                               separators=(",", ":")) + "\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--register", type=Path, help="Measure the completed dense atlas for both the film and Godot.")
    args = parser.parse_args()
    if args.register:
        register_motion(args.register)
    else:
        paint()
