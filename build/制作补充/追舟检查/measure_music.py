from pathlib import Path
import subprocess
import sys
import numpy as np
from scipy import signal

source = Path(sys.argv[1])
out = Path(__file__).parent
raw = subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(source), "-ar", "12000", "-ac", "1", "-f", "f32le", "-"])
wave = np.frombuffer(raw, "<f4")
hop = 60
size = 480
frames = np.lib.stride_tricks.sliding_window_view(wave, size)[::hop]
spectrum = np.abs(np.fft.rfft(frames * np.hanning(size)))
flux = np.maximum(0, np.diff(np.log1p(9 * spectrum), axis=0))
env = flux[:, 2:151].mean(axis=1)
bass = flux[:, 2:13].mean(axis=1)
times = np.arange(len(env)) * .005 + .025
np.savez(out / f"{source.stem}-timing.npz", t=times, env=env, bass=bass)
periods = 60 / np.arange(77, 151, .15)
for k in range(0, int(times[-1]) - 8, 16):
    cut = (times >= k) & (times < k + 16)
    t, w = times[cut], env[cut]
    corr = np.exp(-2j * np.pi * t[None, :] / periods[:, None]) @ w
    peaks = signal.find_peaks(np.abs(corr))[0]
    peaks = sorted(peaks, key=lambda idx: abs(corr[idx]), reverse=True)[:3]
    print(k, [(round(60 / periods[i], 2), round(-np.angle(corr[i]) * periods[i] / (2 * np.pi) * 1000), round(abs(corr[i]) / w.sum(), 2)) for i in peaks])
