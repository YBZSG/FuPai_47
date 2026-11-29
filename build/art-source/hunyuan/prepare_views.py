"""Split the approved costume boards without clipping cloth, fingertips or helmet plumes."""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent
VIEWS = ("front", "right", "back")


def prepare(role):
    folder = ROOT / role
    sheet = Image.open(folder / "三视图.png").convert("RGBA")
    alpha = np.array(sheet.getchannel("A"))
    occupied = (alpha > 90).sum(axis=0) > 1
    edges = [0]
    for start, end in ((0.27, 0.45), (0.54, 0.73)):
        columns = np.arange(round(start * sheet.width), round(end * sheet.width))
        empty = columns[~occupied[columns]]
        runs = np.split(empty, np.flatnonzero(np.diff(empty) > 1) + 1)
        gap = max(runs, key=len)
        if len(gap) < 6:
            raise ValueError(f"{role}: adjacent figures overlap")
        edges.append(int((gap[0] + gap[-1]) // 2))
    edges.append(sheet.width)
    alpha[alpha < 12] = 0
    alpha[alpha >= 250] = 255
    sheet.putalpha(Image.fromarray(alpha))
    figures = [sheet.crop((x0, 0, x1, sheet.height)) for x0, x1 in zip(edges, edges[1:])]
    boxes = [figure.getchannel("A").getbbox() for figure in figures]
    top = min(box[1] for box in boxes)
    floor = max(box[3] for box in boxes)
    scale = 896 / max(floor - top, *(box[2] - box[0] for box in boxes))
    for name, figure, box in zip(VIEWS, figures, boxes):
        cropped = figure.crop((box[0], top, box[2], floor))
        width, height = [round(value * scale) for value in cropped.size]
        resized = cropped.resize((width, height), Image.Resampling.LANCZOS)
        plate = Image.new("RGBA", (1024, 1024))
        plate.paste(resized, ((1024-width)//2, (1024-height)//2))
        plate.save(folder / f"{name}.png", optimize=True)
        white = Image.new("RGB", plate.size, "white")
        white.paste(plate, mask=plate.getchannel("A"))
        white.save(folder / f"{name}.jpg", quality=96, subsampling=0)
        print(f"{role}/{name}: {width} x {height}")


if __name__ == "__main__":
    for role in ("hero", "hermit", "rider"):
        prepare(role)
