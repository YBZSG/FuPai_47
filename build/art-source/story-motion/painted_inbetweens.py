"""Render the full-body dialogue drawings into 113-frame animation atlases."""

import argparse
from pathlib import Path
import subprocess

import numpy as np
from PIL import Image
from departure_keys import breakdowns


ART = Path(__file__).resolve().parents[3] / "assets/art/story"
BACKINGS = ((65, 77, 74), (229, 233, 223))
CELL = 360
COLS = 11
BREAKDOWNS = {
    "traveler_grain": (0, "grain_lift_breakdowns.png"),
    "boy_point": (0, "boy_point_breakdowns.png"),
    "porter_thanks": (6, "porter_thanks_breakdowns.png"),
}


def lift_matte(image):
    # Two neutral backings carry the opacity of black faces, pale sleeves and fine hair
    # through the RGB-only interpolator. Neither color is removed by chroma keying.
    dark, light = np.split(np.asarray(image, dtype=np.float32), 2, axis=1)
    low, high = np.asarray(BACKINGS, dtype=np.float32)
    alpha = np.clip(1 - np.median((light - dark) / (high - low), axis=2), 0, 1)
    alpha[alpha < .035] = 0
    alpha[alpha > .965] = 1
    color = ((dark + light) - (low + high) * (1 - alpha[:, :, None])) / (2 * np.maximum(alpha[:, :, None], .035))
    color[alpha == 0] = 0
    return Image.fromarray(np.dstack((np.clip(color, 0, 255), 255 * alpha)).round().astype(np.uint8))


def interpolate(keys, subdivisions, directory, engine, model, gpu):
    source = directory / "keys"
    output = directory / "predicted"
    source.mkdir(parents=True, exist_ok=True)
    output.mkdir(exist_ok=True)
    for i, cel in enumerate(keys):
        double = Image.new("RGB", (cel.width * 2, cel.height))
        for j, backing in enumerate(BACKINGS):
            plate = Image.new("RGB", cel.size, backing)
            plate.paste(cel, (0, 0), cel)
            double.paste(plate, (j*cel.width, 0))
        double.save(source / f"{i:02d}.png")
    with (output.parent / "rife.log").open("wb") as log:
        # NCNN samples the half-open timeline [0, number of inputs), including
        # a hold after the last input. Only the frames through the final drawing are used.
        count = len(keys) * subdivisions
        subprocess.run([str(engine), "-i", str(source), "-o", str(output), "-n", str(count),
                        "-f", "%04d.png", "-m", str(model), "-g", str(gpu), "-j", "1:2:2"],
                       cwd=engine.parent, stdout=log, stderr=subprocess.STDOUT, check=True)
    dense = sorted(output.glob("*.png"))
    assert len(dense) == count, (directory, len(dense))
    result = []
    for i, file in enumerate(dense[:count - subdivisions + 1]):
        with Image.open(file) as colored:
            if i % subdivisions == 0:
                with Image.open(source / f"{i//subdivisions:02d}.png") as original:
                    error = np.abs(np.asarray(colored, dtype=float) - np.asarray(original))
                    assert error.mean() < 1, (directory, i, error.mean())
                cel = keys[i//subdivisions]
            else:
                cel = lift_matte(colored)
        result.append(cel.resize((CELL, CELL), Image.Resampling.LANCZOS))
    return result


def render(action, engine, model, gpu, work, outdir):
    keys = Image.open(ART / "portrait_animations" / (action + ".png")).convert("RGBA")
    assert keys.size == (4096, 512)
    cels = [keys.crop((512*i, 0, 512*(i+1), 512)) for i in range(8)]
    if action == "traveler_depart":
        # Estimate the movement of the cloth and limbs in body coordinates. The crossing step
        # moves a third of a cell and would dissolve between two locations in a stationary frame.
        poses = breakdowns(cels)
        centered = []
        for _, cel, hip in poses:
            layer = Image.new("RGBA", cel.size)
            layer.paste(cel, (256 - hip, 0))
            centered.append(layer)
        flow = interpolate(centered, 16, work / action, engine, model, gpu)
        dense = []
        for j in range(len(poses) - 1):
            start, original, hip = poses[j]
            end, _, next_hip = poses[j + 1]
            dense.append(original.resize((CELL, CELL), Image.Resampling.LANCZOS))
            for i in range(start + 1, end):
                t = (i - start) / (end - start)
                cel = flow[16*j + round(16*t)]
                x = (hip + (next_hip - hip)*t - 256) * CELL / 512
                dense.append(cel.transform(cel.size, Image.Transform.AFFINE,
                                           (1, 0, -x, 0, 1, 0), Image.Resampling.BICUBIC))
        dense.append(cels[-1].resize((CELL, CELL), Image.Resampling.LANCZOS))
    else:
        dense = interpolate(cels, 16, work / action, engine, model, gpu)
    if action in BREAKDOWNS:
        segment, path = BREAKDOWNS[action]
        strip = Image.open(Path(__file__).with_name("portrait-sources") / path)
        detail = [cels[segment], *(strip.crop((512*i, 0, 512*(i+1), 512)) for i in range(4)), cels[segment+1]]
        refined = interpolate(detail, 4, work / (action + "-detail"), engine, model, gpu)
        start = segment * 16
        dense[start:start+17] = [refined[i] for i in (0, 2, *range(4, 17), 18, 20)]
    sheet = Image.new("RGBA", (COLS*CELL, COLS*CELL))
    for i, cel in enumerate(dense):
        sheet.paste(cel, (i%COLS*CELL, i//COLS*CELL))
    outdir.mkdir(parents=True, exist_ok=True)
    sheet.save(outdir / (action + ".png"), compress_level=6)
    print(action, len(dense), "full drawings", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", type=Path, required=True)
    parser.add_argument("--model", type=Path, required=True)
    parser.add_argument("--gpu", type=int, required=True)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--output", type=Path, default=ART / "portrait_motion")
    parser.add_argument("actions", nargs="+")
    args = parser.parse_args()
    for name in args.actions:
        render(name, args.engine, args.model, args.gpu, args.work, args.output)
