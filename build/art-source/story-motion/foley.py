"""Render short scene ambiences and foley independently of the song transport."""
from pathlib import Path
import subprocess

import numpy as np
from scipy.signal import butter, sosfilt

OUT = Path(__file__).resolve().parents[3] / "assets/audio/story/foley"
RATE = 24000
rng = np.random.default_rng(1558)


def time(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def air(t, low, high):
    band = butter(3, [low, high], fs=RATE, btype="bandpass", output="sos")
    return sosfilt(band, rng.normal(size=len(t)))


def knock(t, pitch, ring):
    return (np.sin(2*np.pi*pitch*t + 2*(1-np.exp(-t*65))) +
            .35*np.sin(2*np.pi*pitch*2.57*t)) * np.exp(-t/ring) * (1-np.exp(-t*550))


def write(name, samples, loop=False):
    peak = np.max(np.abs(samples))
    args = ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-"]
    if loop:
        args += ["-metadata", "LOOPSTART=0"]
    subprocess.run(args + ["-c:a", "libvorbis", "-q:a", "5", str(OUT / (name+".ogg"))],
                   input=np.asarray(samples * .68 / peak, dtype="<f4").tobytes(), check=True)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    t = time(8)
    for name, low, high, rhythm in [("river",100,1300,.5), ("wind",160,2100,.25),
                                     ("stream",690,4200,.875), ("night",180,880,.375)]:
        wash = air(t, low, high) * (.60 + .30*np.sin(2*np.pi*rhythm*t + .6*np.sin(t*np.pi*.5)))
        if name == "night":
            wash += .025*np.sin(2*np.pi*3200*t) * np.maximum(0,np.sin(2*np.pi*1.5*t))**7
        if name in ["river","stream"]:
            wash += .07*np.sin(2*np.pi*(520*t+14*np.sin(2*np.pi*.5*t))) * np.maximum(0,np.sin(np.pi*1.5*t))**12
        # Match both loop ends over a short stretch of the same sound.
        fade = np.linspace(0,1,3600)
        wash[-len(fade):] = wash[-len(fade):]*(1-fade) + wash[:len(fade)]*fade
        write(name, wash[len(fade):], True)
    for name, pitch, ring, times in [
        ("board",193,.085,[0,.19]), ("stone",520,.055,[0,.11,.185,.23]),
        ("steps",103,.067,[0,.46]), ("four_steps",112,.09,[0,.5,1.5]),
        ("hooves",185,.075,[0,.15,.4,.55,.76,.89]), ("alarm",85,.18,[0,.24,.48,.77]),
        ("watch",138,.32,[0,.52]), ("door",110,.15,[0,.09]), ("market",435,.08,[0,.29,.70])]:
        wave = np.zeros(len(time(times[-1]+.85)))
        hit = time(.75)
        for index, start in enumerate(times):
            loc = round(start*RATE)
            tap = knock(hit,pitch*(1+.04*(index%2)),ring)
            tap += air(hit,240,2400)*np.exp(-hit*38)*.32
            wave[loc:loc+len(hit)] += tap*(1-.10*(index%2))
        write(name,wave)
    for name, low, high, length in [("oar",130,1800,1.05),("leaves",1200,6400,.72),
                                    ("fan",800,4800,.26),("cloth",530,2550,.42),
                                    ("paper",1200,5100,.56),("rope",430,2100,.32),("blade",1650,6200,.32)]:
        t = time(length)
        rustle = air(t,low,high)*np.sin(np.pi*t/length)**1.5*(.65+.35*np.sin(2*np.pi*11*t)**2)
        rustle += knock(t,1930 if name=="blade" else 190,.08)*(.32 if name in ["blade","fan"] else .09)
        write(name,rustle)


if __name__ == "__main__":
    main()
