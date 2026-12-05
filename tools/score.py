"""Render the original two-minute study at 112 BPM. Requires numpy, scipy and ffmpeg."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess
import numpy as np
from scipy.io.wavfile import write
from scipy.signal import lfilter

RATE = 32000
BEAT = 60 / 112
rng = np.random.default_rng(141)
mix = np.zeros((round(224 * BEAT * RATE) + RATE, 2), dtype=np.float32)


def place(beat, wave, gain, pan=0.0):
    start = round(beat * BEAT * RATE)
    n = min(len(wave), len(mix) - start)
    mix[start:start + n] += (wave[:n, None] * gain *
                              np.sqrt([(1 - pan) / 2, (1 + pan) / 2]))


def tone(midi, length, instrument):
    t = np.arange(round(length * RATE)) / RATE
    f = 440 * 2 ** ((midi - 69) / 12)
    if instrument == "flute":
        phase = 2 * np.pi * f * t + .055 * np.sin(2 * np.pi * 5.3 * t)
        env = np.minimum(t / .09, 1) * np.minimum((length - t) / .17, 1)
        return env * (.82 + .10 * np.sin(14*t)) * (np.sin(phase) + .13*np.sin(2*phase))
    phase = 2 * np.pi * (f * t + .10 * (1 - np.exp(-40 * t)))
    attack = np.minimum(t / .004, 1)
    tail = np.minimum((length - t) / .05, 1)
    return attack * tail * (np.sin(phase) * np.exp(-3.5*t) +
                            .40 * np.sin(2.002*phase) * np.exp(-6*t) +
                            .20 * np.sin(3.01*phase) * np.exp(-8*t) +
                            .07 * np.sin(5*phase) * np.exp(-12*t))


for b in range(224):
    t = np.arange(round(.48*RATE)) / RATE
    drum = np.sin(2*np.pi*(66*t + 1.9*(1-np.exp(-30*t)))) * np.exp(-11*t)
    wood = (np.sin(2*np.pi*890*t) + .5*np.sin(2*np.pi*1461*t)) * np.exp(-67*t)
    if b < 8 or b >= 220:
        if b % 4 != 2:
            place(b, drum + .24*wood, .41 if b % 4 == 0 else .29)
    else:
        place(b, drum + .15*wood if b % 2 == 0 else .7*wood + .17*drum,
              .39 if b % 4 == 0 else .28)
        if b % 4 == 3 and b >= 40:
            place(b + .5, wood, .10, -.28)
    if b < 4 or b >= 220:
        continue
    base = [50, 48, 43, 45, 50, 53, 48, 45][(b//8) % 8]
    if b % 4 == 0:
        place(b, tone(base - 12, 1.65, "string"), .33, -.13)
    if b % 2 == 0:
        place(b + .5, tone(base + (7 if b%4 else 12), .9, "string"), .16, .4)

phrases = [[69,72,74,76,74,72], [67,69,72,69,67,64], [64,67,69,72,69,67],
           [67,64,62,64,67,69], [74,76,79,76,74,72], [72,69,67,64,62,67]]
for start in range(8, 220, 8):
    phase = (start//8) % len(phrases)
    if start >= 192:
        phase = ((start-36)//8) % len(phrases)
    for offset, pitch in zip([0, 1.5, 2, 3.5, 5, 6], phrases[phase]):
        place(start + offset, tone(pitch, 1.12, "string"), .23, -.27)
    if 40 <= start < 216 and start % 16 == 8:
        for offset, pitch, dur in [(0, phrases[phase][0], 2.4), (3, phrases[phase][2], 2.7),
                                    (6, phrases[phase][5], 1.35)]:
            place(start + offset, tone(pitch, dur*BEAT, "flute"), .115, .35)

for delay, gain in [(.113, .085), (.221, .051)]:
    samples = int(delay * RATE)
    mix[samples:] += mix[:-samples, ::-1] * gain
mix = np.tanh(mix * 1.25)
mix *= .90 / np.max(np.abs(mix))
assets = Path(__file__).resolve().parents[1] / "assets"
with TemporaryDirectory() as temp:
    wav = Path(temp) / "bamboo.wav"
    write(wav, RATE, (mix*32767).astype(np.int16))
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(wav), "-c:a", "libvorbis",
                    "-q:a", "4", str(assets / "bamboo.ogg")], check=True)

for name, f, duration in [("cut", 560, .13), ("miss", 125, .18), ("count", 840, .095)]:
    t = np.arange(round(duration*RATE))/RATE
    hit = np.sin(2*np.pi*f*t) * np.exp(-t*30)
    if name == "cut":
        noise = lfilter([1, -.8], [1], rng.normal(0, 1, len(t)))
        hit = .23*hit + .25*noise*np.exp(-t*49)
    env = np.minimum(t/.002,1) * np.minimum((duration-t)/.02,1)
    write(assets / (name+".wav"), RATE, (hit*env*15000).astype(np.int16))
