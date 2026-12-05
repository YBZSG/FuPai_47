"""Master the YuE2 take without changing its melody, harmony or percussion.

Usage: python music_source/render_chasing_boat.py G:/YuE2-Studio/data/media
"""

import json
import subprocess
import sys
from pathlib import Path

import numpy as np


HERE = Path(__file__).resolve().parent
RATE = 48_000


def main(media: Path) -> None:
    take = json.loads((HERE / "chasing_boat.json").read_text(encoding="utf8"))
    source = media / (take["song_id"] + ".flac")
    raw = subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(source), "-ac", "2",
        "-ar", str(RATE), "-f", "f32le", "-",
    ])
    samples = np.frombuffer(raw, "<f4").reshape(-1, 2)
    beat = 60 / take["output_bpm"]
    frames = round(take["length_beats"] * beat * RATE)
    overlap = round(take["joining_beats"] * beat * RATE)
    source_index = np.arange(-overlap, frames) * (take["source_beat_seconds"] / beat)
    source_index += take["source_downbeat_seconds"] * RATE
    if source_index[0] < 0 or source_index[-1] >= len(samples):
        raise ValueError("The YuE2 take does not contain the full loop and its lead-in.")
    left = source_index.astype(np.int64)
    fraction = (source_index - left)[:, None].astype(np.float32)
    rendered = samples[left] * (1 - fraction) + samples[left + 1] * fraction
    loop = rendered[overlap:]
    blend = np.linspace(0, 1, overlap, dtype=np.float32)[:, None]
    blend = blend * blend * (3 - 2 * blend)
    loop[-overlap:] = loop[-overlap:] * (1 - blend) + rendered[:overlap] * blend
    loop *= min(1.0, 0.82 / np.max(abs(loop)))

    ffmpeg = [
        "ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE),
        "-ac", "2", "-i", "-", "-metadata", "artist=YuE2 Studio / 符拍",
        "-metadata", f"title={take['title']}",
    ]
    root = HERE.parent
    subprocess.run(ffmpeg + ["-c:a", "libvorbis", "-q:a", "7",
                             str(root / "assets/audio/chasing_boat.ogg")],
                   input=loop.tobytes(), check=True)
    subprocess.run(ffmpeg + ["-c:a", "flac", "-sample_fmt", "s32",
                             "-metadata", "LOOPSTART=0", "-metadata", f"LOOPEND={frames}",
                             str(root / "build/previews/追舟-灯过险滩-纯器乐.flac")],
                   input=loop.tobytes(), check=True)
    print(f"{frames} stereo frames, {frames / RATE:.3f} s, loop join {max(abs(loop[0] - loop[-1])):.5f}")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
