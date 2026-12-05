"""从第一章正式器乐混音提取八分音符强弱，与石磬共同使用的有声音级。"""
import json
import subprocess
from pathlib import Path

import numpy as np
from scipy.signal import find_peaks, stft

root = Path(__file__).resolve().parents[1]
chart = root / "data/charts/valley.json"
score = json.loads(chart.read_text("utf8"))
rate = 24000
raw = subprocess.check_output([
    "ffmpeg", "-v", "error", "-i", str(root / score["audio_path"].removeprefix("res://")),
    "-ac", "1", "-ar", str(rate), "-f", "f32le", "-",
])
samples = np.frombuffer(raw, dtype="<f4")
freqs, times, spectrum = stft(samples, rate, nperseg=1024, noverlap=784)
levels = np.log1p(180 * abs(spectrum[(freqs > 90) & (freqs < 8500)]))
flux = np.maximum(0, np.diff(levels, axis=1, prepend=levels[:, :1])).mean(axis=0)
step = 30 / score["bpm"]
attacks, tones = [], []
bars = np.asarray(score["bar_starts_ms"]) / 1000
for start in np.interp(np.arange((len(bars)-1)*8) / 8, np.arange(len(bars)), bars):
    if start + .23 > len(samples)/rate: break
    onset = flux[(times >= start - .045) & (times < start + .085)]
    wave = samples[int((start+.025)*rate):int((start+.23)*rate)]
    attacks.append(onset.max() + .48 * np.sqrt(np.mean(wave**2)))
    magnitude = abs(np.fft.rfft(wave * np.hanning(len(wave)), n=8192))
    peaks, _ = find_peaks(magnitude)
    peaks = peaks[(peaks * rate / 8192 >= 170) & (peaks * rate / 8192 < 1400)]
    # 采用这一格实际响起的主峰音级，折回石磬的明亮音区。
    if not peaks.size:
        tones.append(-1)
        continue
    hz = peaks[np.argmax(magnitude[peaks])] * rate / 8192
    midi = round(69 + 12*np.log2(hz/440))
    tones.append(74 + (midi-74) % 12)
lo, hi = np.percentile(attacks, [7, 95])
strength = np.clip((np.array(attacks)-lo)/(hi-lo), 0, 1)
grid = {"step_ms": round(step*1000), "strength": np.rint(strength*100).astype(int).tolist(), "midi": tones}
score["performance_grid"] = grid
# 谱面事件沿用关卡作者的排版。连续采样值各用一行。
text = chart.read_text("utf8")
marker = ',\n  "performance_grid": '
base = text.split(marker)[0] if marker in text else text.rstrip()[:-1].rstrip()
chart.write_text(base + marker + json.dumps(grid, separators=(",", ":")) + "\n}\n", encoding="utf8")
print(f"{len(tones)} eighth notes, creek dynamics {strength[192:256].min():.2f}..{strength[192:256].max():.2f}")
