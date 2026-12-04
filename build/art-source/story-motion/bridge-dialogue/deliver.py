"""Deliver the five Godot Theora shots and a share copy from the two RAEA compositions."""

import argparse
import json
import shutil
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
TIMING = json.loads((HERE / "timing.json").read_text(encoding="utf-8"))
FPS = TIMING["fps"]
WIDTH, HEIGHT = 1280, 720


def ffmpeg(*args, executable="ffmpeg"):
    subprocess.run([executable, "-nostdin", "-y", "-v", "error", "-xerror", *map(str, args)], check=True)


def probe(path):
    return json.loads(subprocess.check_output(["ffprobe", "-v", "error", "-show_streams", "-show_format",
                                               "-of", "json", str(path)], encoding="utf-8"))


def install(source, target):
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=target.parent, prefix=".bridge-render-", delete=False) as tmp:
        with source.open("rb") as rendered:
            shutil.copyfileobj(rendered, tmp)
        staged = Path(tmp.name)
    staged.replace(target)


def game(work, encoder):
    dest = work / "game"
    dest.mkdir(exist_ok=True)
    starts = [line["start"] for line in TIMING["lines"]] + [TIMING["frames"]]
    jobs = list(enumerate(zip(starts, starts[1:]), 1))

    def encode(job):
        index, (start, end) = job
        length = end - start
        clip = dest / f"line_{index:02}.ogv"
        end_frame = clip.with_suffix(".png")
        ffmpeg("-i", work / "clean.mp4", "-vf", f"trim=start_frame={start}:end_frame={end},setpts=PTS-STARTPTS",
               "-an", "-c:v", "libtheora", "-q:v", "8", "-pix_fmt", "yuv420p", "-g", str(FPS), clip,
               executable=encoder)
        ffmpeg("-i", clip, "-f", "null", "-")
        metadata = probe(clip)
        streams = metadata["streams"]
        if (len(streams) != 1 or streams[0]["codec_name"] != "theora" or streams[0]["width"] != WIDTH
                or streams[0]["height"] != HEIGHT or streams[0]["r_frame_rate"] != f"{FPS}/1"
                or abs(float(metadata["format"]["duration"]) - length / FPS) > .51 / FPS):
            raise ValueError(f"{clip.name} does not match frames [{start}, {end}) at {FPS} fps")
        # A Theora duplicate may span several display frames. Select the presentation frame after rate expansion.
        ffmpeg("-i", clip, "-vf", f"tpad=stop_mode=clone:stop_duration=1,fps={FPS},select=eq(n\\,{length-1})",
               "-frames:v", "1", end_frame)
        with Image.open(end_frame) as image:
            if image.size != (WIDTH, HEIGHT):
                raise ValueError(f"{end_frame.name} does not match its movie")
        return clip, end_frame

    with ThreadPoolExecutor(max_workers=2) as pool:
        files = list(pool.map(encode, jobs))
    output = ROOT / "assets/art/story/bridge_film"
    for (index, (start, end)), pair in zip(jobs, files):
        for src in pair:
            install(src, output / src.name)
        print(f"line_{index:02}   [{start},{end})  {end-start} frames  {pair[0].stat().st_size} bytes")


def share(work):
    encoded = work / "bridge-share.mp4"
    ffmpeg("-i", work / "film.mp4", "-i", work / "mix.wav", "-map", "0:v:0", "-map", "1:a:0",
           "-c:v", "copy", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart",
           "-metadata", "title=符拍 · 桥上的粮担", "-t", f"{TIMING['frames'] / FPS:.9f}", encoded)
    ffmpeg("-i", encoded, "-map", "0:v:0", "-map", "0:a:0", "-f", "null", "-")
    metadata = probe(encoded)
    video, audio = metadata["streams"]
    if (video["codec_name"] != "h264" or video["width"] != WIDTH or video["height"] != HEIGHT
            or video["r_frame_rate"] != f"{FPS}/1" or int(video["nb_frames"]) != TIMING["frames"]
            or audio["codec_name"] != "aac"):
        raise ValueError("Share copy has an unexpected video or audio stream")
    target = ROOT / "build/previews/桥上的粮担-旧版RAEA分镜.mp4"
    install(encoded, target)
    print(target, video["nb_frames"], FPS, metadata["format"]["duration"], audio["codec_name"])


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("part", choices=["game", "share"])
    cli.add_argument("work", type=Path)
    cli.add_argument("--theora", default="ffmpeg")
    args = cli.parse_args()
    if args.part == "game":
        game(args.work, args.theora)
    else:
        share(args.work)
