#!/usr/bin/env python3
"""Regenerate story voiceovers from data/story/StoryScript.gd using Qwen3-TTS-Flash + Edge-TTS."""

import argparse
import asyncio
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from urllib.parse import urlsplit
import requests
import edge_tts

ROOT = Path(__file__).resolve().parent.parent
STORY_SCRIPT = ROOT / "data" / "story" / "StoryScript.gd"
VOICE_DIR = ROOT / "assets" / "audio" / "story" / "voice"
KEY_FILE = Path.home() / "Desktop" / "qwen-TTS 3.1api-key.txt"
QWEN_URL = "https://dashscope.aliyuncs.com/api/v1/services/aigc/multimodal-generation/generation"

# Punctuation sent to the actor for the rehearsal counts and the hushed street question.
SPOKEN_PUNCTUATION = {
    "prologue_bamboo_intro_03": ("一、二、稳住……", "一，二，稳住。"),
    "ch3_lantern_intro_03": ("可听见他们", "可听见，他们"),
}

# Character voice mapping (auditioned and verified)
SPEAKER_CAST = {
    "旁白": ("qwen", "Kai", {"atempo": 1.02}),
    "少年": ("qwen", "Moon", {"atempo": 1.0}),
    "男孩": ("edge", "zh-CN-YunxiaNeural", {"rate": "+3%", "pitch": "+2Hz"}),
    "孩子": ("edge", "zh-CN-YunxiaNeural", {"rate": "+5%", "pitch": "+4Hz"}),
    "阿公": ("qwen", "Eldric Sage", {"atempo": 1.12}),
    "隐士": ("qwen", "Eldric Sage", {"atempo": 1.02}),
    "挑担人": ("qwen", "Ethan", {"atempo": 1.02}),
    "赶车人": ("qwen", "Ethan", {"atempo": 1.05}),
    "糕铺摊主": ("qwen", "Maia", {"atempo": 1.04}),
    "岸上乡亲": ("qwen", "Katerina", {"atempo": 1.06}),
    "船家": ("qwen", "Dylan", {"atempo": 1.0}),
    "乡邻": ("qwen", "Dylan", {"atempo": 1.08}),
    "店主": ("qwen", "Serena", {"atempo": 1.02}),
    "外地船工": ("qwen", "Dylan", {"atempo": 1.06}),
    "守门管事": ("edge", "zh-CN-YunyangNeural", {"rate": "+4%", "pitch": "-2Hz"}),
    "流寇寨主": ("edge", "zh-CN-YunjianNeural", {"rate": "+4%", "pitch": "-6Hz"}),
    "拦桥恶徒": ("edge", "zh-CN-YunjianNeural", {"rate": "+6%", "pitch": "-4Hz"}),
}


def parse_story_script(path: Path) -> list[tuple[str, int, str, str]]:
    text = path.read_text(encoding="utf-8")
    scene_re = re.compile(r'^\t"([a-z0-9_]+)":\s*\{', re.MULTILINE)
    line_re = re.compile(r'"speaker":\s*"([^"]+)".*?"text":\s*"([^"]+)"')
    entries: list[tuple[str, int, str, str]] = []
    matches = list(scene_re.finditer(text))
    for i, m in enumerate(matches):
        scene_id = m.group(1)
        start = m.end()
        end = matches[i + 1].start() if i + 1 < len(matches) else len(text)
        block = text[start:end]
        for idx, lm in enumerate(line_re.finditer(block), start=1):
            entries.append((scene_id, idx, lm.group(1), lm.group(2)))
    return entries


def synth_qwen(api_key: str, voice: str, text: str, out_raw: Path) -> None:
    for attempt in range(4):
        try:
            r = requests.post(
                QWEN_URL,
                json={
                    "model": "qwen3-tts-flash",
                    "input": {
                        "text": text,
                        "voice": voice,
                        "language_type": "Chinese",
                    },
                },
                headers={
                    "Authorization": f"Bearer {api_key}",
                    "Content-Type": "application/json",
                },
                timeout=45,
            )
            if r.status_code == 429 and attempt < 3:
                time.sleep(2.0 * (attempt + 1))
                continue
            r.raise_for_status()
            address = urlsplit(r.json()["output"]["audio"]["url"])
            if address.scheme not in ("http", "https") or not (address.hostname or "").endswith(".aliyuncs.com"):
                raise ValueError("DashScope returned an unexpected audio host")
            media = requests.get(address._replace(scheme="https").geturl(), timeout=45, allow_redirects=False)
            if media.status_code != 200:
                raise RuntimeError(f"DashScope audio download returned HTTP {media.status_code}")
            out_raw.write_bytes(media.content)
            return
        except Exception as exc:
            if attempt == 3:
                raise RuntimeError(f"Qwen TTS failed for [{voice}] {text}: {exc}") from exc
            time.sleep(1.5 * (attempt + 1))


async def synth_edge(voice: str, text: str, opts: dict, out_raw: Path) -> None:
    comm = edge_tts.Communicate(
        text,
        voice,
        rate=opts.get("rate", "+0%"),
        pitch=opts.get("pitch", "+0Hz"),
    )
    await comm.save(str(out_raw))


def convert_to_ogg(src: Path, dst: Path, atempo: float = 1.0) -> None:
    filters = []
    if abs(atempo - 1.0) > 1e-3:
        filters.append(f"atempo={atempo:.3f}")
    filters.append("silenceremove=start_periods=1:start_silence=0.05:start_threshold=-45dB")
    filters.append("loudnorm=I=-16:TP=-1.5:LRA=11")
    cmd = [
        "ffmpeg", "-y", "-loglevel", "error",
        "-i", str(src),
        "-af", ",".join(filters),
        "-ar", "44100", "-ac", "1",
        "-c:a", "libvorbis", "-q:a", "5",
        str(dst),
    ]
    subprocess.run(cmd, check=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--line", action="append", metavar="ID", help="Generate a single line, e.g. ch3_lantern_intro_03. May be repeated.")
    args = parser.parse_args()
    entries = parse_story_script(STORY_SCRIPT)
    if args.line:
        selected = set(args.line)
        entries = [row for row in entries if f"{row[0]}_{row[1]:02d}" in selected]
        missing = selected - {f"{row[0]}_{row[1]:02d}" for row in entries}
        if missing:
            parser.error(f"Unknown story line: {', '.join(sorted(missing))}")

    api_key = ""
    if any(SPEAKER_CAST.get(speaker, ("qwen",))[0] == "qwen" for _, _, speaker, _ in entries):
        if not KEY_FILE.exists():
            print(f"ERROR: API key file not found: {KEY_FILE}", file=sys.stderr)
            sys.exit(1)
        api_key = KEY_FILE.read_text(encoding="utf-8-sig").strip()
    VOICE_DIR.mkdir(parents=True, exist_ok=True)
    print(f"Generating {len(entries)} lines from {STORY_SCRIPT.name}")
    expected_files: set[str] = set()

    with tempfile.TemporaryDirectory(dir=VOICE_DIR, prefix=".takes-") as tmp:
        tmp_dir = Path(tmp)
        for i, (scene_id, idx, speaker, text) in enumerate(entries, start=1):
            line_id = f"{scene_id}_{idx:02d}"
            filename = f"{line_id}.ogg"
            expected_files.add(filename)
            out_ogg = VOICE_DIR / filename
            engine, voice, opts = SPEAKER_CAST.get(speaker, ("qwen", "Ethan", {"atempo": 1.0}))
            raw_ext = ".wav" if engine == "qwen" else ".mp3"
            raw_file = tmp_dir / f"{line_id}{raw_ext}"
            if line_id in SPOKEN_PUNCTUATION:
                text = text.replace(*SPOKEN_PUNCTUATION[line_id])

            if engine == "qwen":
                synth_qwen(api_key, voice, text, raw_file)
            else:
                asyncio.run(synth_edge(voice, text, opts, raw_file))
            rendered = tmp_dir / filename
            convert_to_ogg(raw_file, rendered, atempo=opts.get("atempo", 1.0))
            rendered.replace(out_ogg)

            print(f"[{i:02d}/{len(entries)}] {filename} ({speaker} -> {engine}:{voice})")
            if engine == "qwen":
                time.sleep(0.18)

    if args.line:
        return

    # Remove stale voice files not referenced by current StoryScript.gd
    removed = 0
    for old_file in VOICE_DIR.glob("*.ogg"):
        if old_file.name not in expected_files:
            old_file.unlink()
            imp = Path(str(old_file) + ".import")
            if imp.exists():
                imp.unlink()
            removed += 1
            print(f"Removed stale voice: {old_file.name}")

    print(f"Done! Generated {len(expected_files)} voice files, removed {removed} stale files.")


if __name__ == "__main__":
    main()
