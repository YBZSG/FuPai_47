"""Stage the bridge film from the same dialogue, painted poses and sound used by Godot."""

import argparse
import json
import re
import shutil
import subprocess
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
GAME = HERE.parents[3]
POSES = ("traveler_grain", "traveler_ask", "porter_thanks", "porter_point", "traveler_depart")


def register_feet(frame, pose):
    side = frame.width
    top = side * 4 // 5
    # The bag rests beside the traveler's right boot in the first lift drawing.
    right = round(side * .59) if pose == "traveler_grain" else side - 1
    ink = frame.getchannel("A").crop((1, top, right, side - 1)).point(lambda a: 255 if a >= 170 else 0)
    rows = ink.tobytes()
    sole_stroke = bytes([255]) * max(3, round(side * .01))
    for y in reversed(range(ink.height)):
        if sole_stroke in rows[y * ink.width:(y + 1) * ink.width]:
            break
    else:
        raise ValueError(f"No supporting sole in {pose}")
    contact = 351.5 if pose.startswith("porter_") else 337.5
    offset = round(contact * side / 360 - .5) - (top + y)
    # Use Godot's one-pixel atlas gutter. Translate the intact drawing in whole source pixels.
    aligned = Image.new("RGBA", frame.size)
    aligned.paste(frame.crop((1, 1, side - 1, side - 1)), (1, 1 + offset))
    return aligned


def stage(work, layout):
    media = work / "media"
    media.mkdir(parents=True, exist_ok=True)
    timing = json.loads((HERE / "timing.json").read_text(encoding="utf-8"))
    story = (GAME / "data/story/StoryScript.gd").read_text(encoding="utf-8")
    scene = story.split('"ch1_bridge_outro": {', 1)[1].split('\n\t},', 1)[0]
    lines = re.findall(r'"speaker":\s*"([^"]+)".*?"text":\s*"([^"]+)"', scene)
    captions = [(line["speaker"], "".join(chunk[1] for chunk in line["captions"])) for line in timing["lines"]]
    if lines != captions:
        raise ValueError("Bridge captions no longer match the spoken script in StoryScript.gd")
    for name in ("edit.tsx", "clean.tsx", "picture.tsx", "timing.json"):
        shutil.copy2(HERE / name, work / name)
    shutil.copy2(HERE.parent / "live2d/bridge-sampled.json", work / "bridge-sampled.json")
    shutil.copy2(GAME / "data/story/acting_posture.json", work / "posture-sampled.json")
    shutil.copy2(GAME / "data/story/traveler_departure.json", work / "traveler-departure.json")
    for art in (HERE / "assets").glob("*.png"):
        shutil.copy2(art, media / art.name)
    background = Image.open(media / "bridge-background.png")
    background.filter(ImageFilter.GaussianBlur(background.width / 600)).save(media / "bridge-soft.png")
    shutil.copy2(GAME / "assets/fonts/brush.ttf", media / "brush.ttf")

    for pose in POSES:
        folder = "portrait_animations" if layout else "portrait_motion"
        sheet = Image.open(GAME / "assets/art/story" / folder / (pose + ".png")).convert("RGBA")
        if not layout and sheet.size != (3960, 3960):
            raise ValueError(f"{pose} should contain 11 by 11 cells at 360 px; received {sheet.size}")
        for index in range(113):
            cell = round(index / 16) if layout else index
            side, columns = (512, 8) if layout else (360, 11)
            x, y = cell % columns * side, cell // columns * side
            frame = sheet.crop((x, y, x + side, y + side))
            if pose.startswith("porter_"):
                frame = frame.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            register_feet(frame, pose).save(media / f"{pose}-{index}.png")

    # The grain sack lying on the planks is the very same painted sack visible in the first contact pose.
    sheet = Image.open(GAME / "assets/art/story/portrait_animations/traveler_grain.png").convert("RGBA")
    tile = sheet.crop((0, 0, 512, 512))
    mask = Image.new("L", tile.size)
    ImageDraw.Draw(mask).polygon([
        (336, 404), (344, 400), (356, 397), (384, 399), (384, 490), (307, 490),
        (307, 444), (319, 434), (321, 431), (326, 430), (328, 426), (334, 423),
        (336, 420), (335, 417), (336, 413),
    ], fill=255)
    tile.putalpha(ImageChops.multiply(tile.getchannel("A"), mask))
    tile.crop((308, 396, 382, 485)).save(media / "sack.png")

    sound = GAME / "assets/audio/story"
    for index in range(1, 6):
        src = sound / "voice" / f"ch1_bridge_outro_{index:02}.ogg"
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(src), "-ar", "48000",
                        "-c:a", "pcm_s16le", str(media / f"voice-{index}.wav")], check=True)
    for name in ("cloth", "steps", "board"):
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(sound / "foley" / (name + ".ogg")),
                        "-ar", "48000", "-c:a", "pcm_s16le", str(media / (name + ".wav"))], check=True)
    seconds = timing["frames"] / timing["fps"]
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-stream_loop", "-1", "-i", str(sound / "foley/river.ogg"),
                    "-t", str(seconds), "-ar", "48000", "-c:a", "pcm_s16le", str(media / "river.wav")], check=True)
    print(f"{len(POSES)} poses, {len(lines)} exact dialogue lines, {timing['frames']} frames staged in {work}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("work", type=Path)
    parser.add_argument("--layout", action="store_true", help="Use the eight painted keys to audition camera positions only.")
    options = parser.parse_args()
    stage(options.work, options.layout)
