"""Master a YuE2 performance against the chapter's playable score.

Usage: python music_source/render_performance.py valley /path/to/YuE2/data/media
Only the five instrumental stems in the studio's media folder are used.
"""
import argparse
import json
import re
import subprocess
from bisect import bisect_right
from pathlib import Path

import numpy as np

RATE = 48000
HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
STEMS = ("drums", "bass", "guitar", "piano", "other")
# The creek opens up to half time. In the two river chapters, the daytime
# rowing pulse and the clipped night procession have different dynamics.
DRUM_LEVEL = {
    "valley":    (.66, .86, .77, .39, .77, .92, 1.00, .55),
    "bridge":    (.70, .79, .84, .91, .87, 1.00, .92, .64),
    "stockade":  (.72, .84, .88, .72, .80, .98, 1.00, .65),
    "lantern":   (.58, .72, .80, .92, .59, .94, 1.00, .50),
    "watergate": (.55, .67, .70, .68, .75, .96, .91, .40),
    "beacons":   (.59, .68, .82, .66, .82, .96, .76, .53),
}
# Principal articulation, pitch of the final open string, and stereo spread.
PALETTE = {
    "valley": ("wood", 62, .24), "bridge": ("wire", 55, .32),
    "stockade": ("wood", 50, .18), "lantern": ("wire", 57, .48),
    "watergate": ("silk", 53, .32), "beacons": ("skin", 50, .19),
}


def melody_from_abc(path):
    # All six scores use single lines in 1/32, with accidentals in the key signature.
    scale = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
    keys = {"D": {"F": 1, "C": 1}, "G": {"F": 1}, "Dm": {"B": -1},
            "Am": {}, "F": {"B": -1}}
    times, pitches = [], []
    cursor = 0
    instrument = False
    for line in path.read_text(encoding="utf8").splitlines():
        if line.startswith("K:"):
            alterations = keys[line[2:]]
        elif line.startswith("V:"):
            instrument = line.strip() == "V: Ins"
        elif instrument and not line.startswith("%"):
            for letter, octave, length in re.findall(r"([A-Ga-gz])([,']*)(\d+)", line):
                if letter != "z":
                    note = letter.upper()
                    pitch = 60 + scale[note] + alterations.get(note, 0)
                    pitch += 12 * (letter.islower() + octave.count("'") - octave.count(","))
                    times.append(cursor)
                    pitches.append(pitch)
                cursor += int(length)
    return np.asarray(times), pitches, cursor


def read_stem(path):
    raw = subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "2",
                                   "-ar", str(RATE), "-f", "f32le", "-"])
    return np.frombuffer(raw, "<f4").reshape(-1, 2)


def render(chapter, media, output):
    chart = json.loads((ROOT / "data/charts" / f"{chapter}.json").read_text("utf8"))
    take = json.loads((HERE / "recordings.json").read_text("utf8"))[chapter]
    phrases = chart["phrases"]
    end = phrases[-1]["end_ms"] / 1000
    quarter = 60 / chart["bpm"]
    unit = quarter / 8
    starts, pitches, units = melody_from_abc(HERE / f"{chapter}.abc")
    if abs(units * unit - end) > .00001:
        raise ValueError(f"{chapter}: score lasts {units * unit}s, chapter lasts {end}s")
    size = round(end * RATE)
    mix = np.zeros((size, 2), np.float32)
    offset = round(take["downbeat_ms"] * RATE / 1000)
    section_times = np.array([p["start_ms"] / 1000 for p in phrases])
    tick = np.arange(round(end * 100) + 1) / 100
    # Automation moves into each new phrase over a quarter, without cutting a take.
    change = np.r_[0., np.column_stack((section_times[1:] - quarter, section_times[1:])).ravel()]
    values = np.asarray(DRUM_LEVEL[chapter])
    drums = np.interp(tick, change, np.r_[values[0], np.column_stack((values[:-1], values[1:])).ravel()])
    final_action = chart["notes"][-1]["time_ms"] / 1000
    coda = end - 4 * quarter
    lesson_length = 8 * quarter
    # The last input resolves into an open fifth. Leave the live decay under it.
    tail_points = [0, final_action, coda + .30, end - .24, end]
    backing = np.interp(tick, tail_points, [1, 1, .61, .24, 0])
    backing *= np.interp(tick, [0, lesson_length, lesson_length + 2*quarter], [.66, .66, 1.])
    if chapter == "valley":
        # This performance starts a new swell at the very end of its final note.
        backing *= np.interp(tick, [0, coda, coda + .85, end], [1, 1, .42, .08])
    for stem in STEMS:
        track = read_stem(media / f"{take['song_id']}-{stem}.wav")[offset:offset + size]
        if len(track) < round(coda * RATE):
            raise ValueError(f"{chapter}/{stem} ends before the final measure")
        stem_gain = {"drums": drums, "bass": .91}.get(stem, 1.)
        level = backing * stem_gain
        if chapter == "valley" and stem == "other":
            # On the approach to the second fan exchange, the stones answer alone.
            level *= np.interp(tick, [0, 55, 55.5, 56.85, 57.5, end], [1, 1, 0, 0, 1, 1])
        if chapter in ("valley", "beacons") and stem == "drums":
            phase = (tick / quarter) % 4
            breath = np.interp(phase, [0, 1.84, 2.00, 2.84, 3.00, 4], [1, 1, .20, .20, 1, 1])
            level = level * np.where((tick >= coda - 4*quarter) & (tick < coda), breath, 1)
        gain = np.interp(np.arange(len(track)), tick * RATE, level).astype(np.float32)
        mix[:len(track)] += track * gain[:, None]

    principal, tonic, width = PALETTE[chapter]
    rng = np.random.default_rng(113 + list(PALETTE).index(chapter))
    def pitch_at(sec):
        return pitches[max(0, bisect_right(starts, sec / unit + 1e-6) - 1)]

    def play(sec, voice, midi, gain, pan=0., length=0.):
        # Modal strings, skin and wood add the written attacks that the free
        # YuE2 performance glosses over. Different strike positions vary the colour.
        if voice in ("wire", "silk", "ring"):
            life = length or (.60 if voice == "wire" else .88)
            t = np.arange(round(RATE * life)) / RATE
            f = 440 * 2 ** ((midi - 69) / 12)
            decay = (.23 if voice == "wire" else .34) if not length else length * .46
            point = rng.uniform(.19, .27)
            strike = np.zeros_like(t)
            for h in range(1, 9):
                bend = .00012 if voice == "wire" else .000045
                freq = f * h * (1 + bend * (h*h - 1))
                weight = np.sin(np.pi * point * h) / h ** 1.18
                strike += weight * np.exp(-t * (1 + .18 * (h-1)) / decay) * np.sin(2*np.pi*freq*t)
            strike *= 1 - np.exp(-t * 520)
        elif voice == "skin":
            life = .39
            t = np.arange(round(RATE * life)) / RATE
            f = 95 * 2 ** ((midi % 5 - 2) / 20)
            phase = 2*np.pi*(f*t + .68*(1-np.exp(-t*41)))
            strike = np.sin(phase)*np.exp(-t*13) + .34*np.sin(phase*1.58)*np.exp(-t*29)
            strike += .11*np.sin(phase*2.24)*np.exp(-t*40)
            strike *= 1-np.exp(-t*860)
        else:
            stone = voice == "stone"
            life = .52 if stone else .16
            t = np.arange(round(RATE * life)) / RATE
            f = 440 * 2 ** ((midi-69)/12) if stone else 760 * 2**((midi%7-3)/16)
            if voice == "rim":
                f *= 2.35
            ratios = (1,2.69,4.18) if stone else (1,1.56,2.82)
            losses = (6,12,19) if stone else (32,56,92)
            strike = sum(w*np.sin(2*np.pi*f*r*t)*np.exp(-t*loss)
                         for w,r,loss in zip((1,.46,.25),ratios,losses))
            strike *= 1-np.exp(-t*950)
        noise_count = round(.023 * RATE)
        noise = rng.standard_normal(noise_count)
        strike[:noise_count] += np.diff(noise, prepend=noise[0]) * .065 * np.exp(-t[:noise_count]*247)
        strike[-min(320,len(t)):] *= np.linspace(1,0,min(320,len(t)))
        sample = (strike / np.max(np.abs(strike)) * gain).astype(np.float32)
        stereo = np.sqrt(1 + np.array([-pan, pan], np.float32))
        at = round(sec*RATE)
        count = min(len(sample), size-at)
        mix[at:at+count] += sample[:count,None] * stereo
        # Early room reflection on the opposite side keeps the overdub in the ensemble.
        at += round(.041*RATE)
        count = min(len(sample), size-at)
        if count > 0:
            mix[at:at+count] += .105 * sample[:count,None] * stereo[::-1]

    head_times = {n["time_ms"] for n in chart["notes"]}
    eighth_ms = round(quarter * 500)

    def play_attack(sec, note, gain):
        pan = width * (1 if note.get("dir") in ("right", "up") else -1)
        voice = "stone" if note["enemy_type"] == "stone" else principal
        play(sec, voice, pitch_at(sec), gain, pan)
        # The night march anticipates the next bar's pitch and lets it ring over beat one.
        stamp = note["time_ms"]
        if chapter == "beacons" and stamp % (8*eighth_ms) == 7*eighth_ms and stamp + eighth_ms not in head_times:
            play(sec, "silk", pitch_at(sec + quarter/2), gain*.92, -pan, 1.45*quarter)

    if chapter == "valley":
        for sec, pan in [(55.5, -.27), (56.5, .24)]:
            play(sec, "silk", pitch_at(sec), .18, pan)
    for note in chart["notes"]:
        sec = note["time_ms"] / 1000
        kind = note["type"]
        # Play the first two scored bars back to the player before their first input.
        if lesson_length <= sec < 2*lesson_length:
            play_attack(sec-lesson_length, note, .30)
        pan = width * (1 if note.get("dir") in ("right","up") else -1)
        pitch = pitch_at(sec)
        if kind == "note":
            play_attack(sec, note, .19 if sec < coda else .13)
            if note.get("opponent") == "fan_master" or sec == final_action:
                play(sec, "skin", tonic, .23)
        elif kind == "hold":
            release = sec + note["duration_ms"]/1000
            play(sec, "silk", pitch, .21, pan, release-sec)
            play(release, "wood", pitch_at(release), .17, -pan)
        elif kind == "parry":
            offsets = note.get("volley_offsets_ms", np.linspace(0,note["duration_ms"],4))
            for i, ms in enumerate(offsets):
                play(sec+ms/1000, "wood", pitch+i, (.19,.135,.145,.20)[i], (-1)**i * width)
        elif kind == "slash":
            hits = {s["offset_ms"] for s in note["sub_hits"]}
            for offset_ms in sorted(hits | set(note.get("roll_offsets_ms",[]) if sec >= section_times[6] else [])):
                at = sec + offset_ms/1000
                strong = offset_ms in hits
                if strong:
                    articulation, gain = "wire", .225 if offset_ms == max(hits) else .195
                elif offset_ms % round(quarter * 500):
                    articulation, gain = "rim", .165
                else:
                    articulation, gain = "wood", .073
                play(at, articulation, pitch_at(at), gain, width*(1 if at/quarter % 2<1 else -1))

    # Let the final downbeat speak and ring in the two seconds of the closing gesture.
    for delay, interval, strength, pan in [(0,0,.29,-.17),(.021,7,.17,.22),(.046,12,.13,.09)]:
        play(coda+delay,"ring",tonic+interval,strength,pan,end-coda-delay+.08)
    mix[:192] *= np.linspace(0,1,192)[:,None]
    mix[-round(.055*RATE):] *= np.linspace(1,0,round(.055*RATE))[:,None]

    source = ["ffmpeg","-hide_banner","-nostats","-f","f32le","-ar",str(RATE),"-ac","2","-i","-"]
    pcm = mix.astype("<f4",copy=False).tobytes()
    analysis = subprocess.run(source+["-af","loudnorm=print_format=json","-f","null","-"],
                              input=pcm, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, check=True)
    log = analysis.stderr.decode()
    measured, _ = json.JSONDecoder().raw_decode(log[log.rindex("{"):])
    gain_db = -17.5 - float(measured["input_i"])
    # Compensated lookahead preserves the chart clock. Vorbis carries the precise end granule.
    master = f"volume={gain_db:.3f}dB,alimiter=limit=0.82:attack=4:release=65:level=0:latency=1,atrim=end_sample={size}"
    output.mkdir(parents=True, exist_ok=True)
    dest = output / f"{chapter}.ogg"
    subprocess.run(source+["-loglevel","error","-y","-af",master,"-c:a","libvorbis","-q:a","6",
                           "-metadata","artist=YuE2 Studio / 符拍","-metadata","title="+take["title"],str(dest)],
                   input=pcm,check=True)
    # Keep the project's short rehearsal exports cut from the same mastered performance.
    phrase = phrases[2]
    first_frame = round(phrase["start_ms"] * RATE / 1000)
    last_frame = round(phrase["end_ms"] * RATE / 1000)
    clip_frames = round((phrase["end_ms"] - phrase["start_ms"]) * 16000 / 1000)
    clip_filter = (f"atrim=start_sample={first_frame}:end_sample={last_frame},asetpts=N/SR/TB,"
                   f"aresample=16000,afade=t=in:ns=96,afade=t=out:ss={clip_frames-96}:ns=96")
    subprocess.run(["ffmpeg","-v","error","-y","-i",str(dest),"-af",
                    clip_filter,
                    "-ar","16000","-ac","1","-c:a","pcm_s16le",str(output/f"{chapter}_phrase.wav")],check=True)
    print(f"{chapter}: {size} frames, mix gain {gain_db:+.2f} dB", flush=True)


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("chapter",choices=PALETTE)
    args.add_argument("media",type=Path)
    args.add_argument("--output",type=Path,default=ROOT/"assets/audio")
    opt=args.parse_args()
    render(opt.chapter,opt.media,opt.output)
