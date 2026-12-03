"""Cut the prompt-generated YuE2 performance for the watergate music player.

python music_source/render_endless.py G:/YuE2-Studio/data/media --previews build/previews
"""
import argparse
import json
import subprocess
from pathlib import Path

import numpy as np

from render_performance import HERE, RATE, ROOT, read_stem


PARTS = ("intro", "wave_a", "wave_b", "wave_c", "wave_d")
BARS = (4, 16, 16, 16, 16)
TAIL = RATE // 2


def write_previews(output, previews, title):
    # Audition the actual game assets. The last half second of a module is heard
    # at the same time as the first half second of its successor.
    clips = [read_stem(output / f"endless_{name}.ogg") for name in PARTS]
    starts = np.cumsum([0] + [len(clip) - TAIL for clip in clips])
    full = np.zeros((starts[-1] + TAIL, 2), np.float32)
    for start, clip in zip(starts, clips):
        full[start:start+len(clip)] += clip

    previews.mkdir(parents=True, exist_ok=True)
    ffmpeg = ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE),
              "-ac", "2", "-i", "-", "-metadata", "artist=YuE2 Studio / 符拍",
              "-metadata", f"title={title}"]
    subprocess.run(ffmpeg + ["-c:a", "libmp3lame", "-q:a", "2",
                   str(previews / f"{title}-游戏试听.mp3")], input=full.tobytes(), check=True)

    # In the standalone loop D feeds the first downbeat of A instead of the intro.
    loop = full[starts[1]:starts[-1]].copy()
    loop[:TAIL] = clips[1][:TAIL] + clips[-1][-TAIL:]
    subprocess.run(ffmpeg + ["-c:a", "flac", "-sample_fmt", "s32",
                   "-metadata", "LOOPSTART=0", "-metadata", f"LOOPEND={len(loop)}",
                   str(previews / f"{title}-无缝循环.flac")], input=loop.tobytes(), check=True)


def render(media, output, previews):
    take = json.loads((HERE / "recordings.json").read_text("utf8"))["endless_watergate"]
    performance = read_stem(media / (take["song_id"] + ".flac"))
    cursor = round(take["edit_start_ms"] * RATE / 1000)
    bar_frames = round(4 * 60 / take["bpm"] * RATE)
    body_frames = sum(BARS) * bar_frames
    if cursor + body_frames + TAIL > len(performance):
        raise ValueError("The recording ends before the last boat's outgoing phrase")

    ffmpeg = ["ffmpeg", "-hide_banner", "-nostats", "-f", "f32le", "-ar", str(RATE),
              "-ac", "2", "-i", "-"]
    analysis = subprocess.run(ffmpeg + ["-af", "loudnorm=print_format=json", "-f", "null", "-"],
                              input=performance[cursor:cursor+body_frames].tobytes(),
                              stderr=subprocess.PIPE, check=True)
    report = analysis.stderr.decode()
    loudness, _ = json.JSONDecoder().raw_decode(report[report.rindex("{"):])
    gain_db = min(-17.5 - float(loudness["input_i"]), -2.0 - float(loudness["input_tp"]))
    gain = 10 ** (gain_db / 20)

    # Complementary envelopes add to unity for consecutive excerpts of the
    # original take. On a repeat the same envelopes crossfade the two real phrases.
    incoming = (.5 - .5*np.cos(np.pi*np.arange(TAIL)/(TAIL-1))).astype(np.float32)
    output.mkdir(parents=True, exist_ok=True)
    for name, bars in zip(PARTS, BARS):
        count = bars * bar_frames
        clip = performance[cursor:cursor+count+TAIL].copy() * gain
        if name == "intro":
            clip[:384] *= np.linspace(0, 1, 384)[:,None]
        else:
            clip[:TAIL] *= incoming[:,None]
        clip[count:] *= (1-incoming)[:,None]
        subprocess.run(ffmpeg + ["-v", "error", "-y", "-c:a", "libvorbis", "-q:a", "7",
                       "-metadata", "artist=YuE2 Studio / 符拍",
                       "-metadata", f"title={take['title']} · {name}",
                       str(output / f"endless_{name}.ogg")], input=clip.tobytes(), check=True)
        cursor += count
    if previews is not None:
        write_previews(output, previews, take["title"])
    print(f"{take['title']}: one YuE2 take, {body_frames} playable frames, {gain_db:+.2f} dB")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("media", type=Path)
    parser.add_argument("--output", type=Path, default=ROOT / "assets/audio")
    parser.add_argument("--previews", type=Path)
    args = parser.parse_args()
    render(args.media, args.output, args.previews)
