"""Generate linear RGB limestone data. R = mineral value, G = sand/etching, B = height."""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter


SIZE = 1024
ART = Path(__file__).resolve().parents[3] / "assets" / "art" / "campaign"
rng = np.random.default_rng(704802)
fx = np.fft.rfftfreq(SIZE)[None, :]
fy = np.fft.fftfreq(SIZE)[:, None]


def centered(values):
    return (values - values.mean()) / values.std()


def field(along, across, angle=0):
    """Aperiodic-looking grain on a torus, with Gaussian lengths in texels."""
    theta = np.radians(angle)
    u = fx * np.cos(theta) + fy * np.sin(theta)
    v = -fx * np.sin(theta) + fy * np.cos(theta)
    kernel = np.exp(-2 * np.pi**2 * ((u * along)**2 + (v * across)**2))
    base = np.fft.rfft2(rng.normal(size=(SIZE, SIZE)))
    return centered(np.fft.irfft2(base * kernel, s=(SIZE, SIZE)))


# Read the stone quadrant of the existing architectural ink plate. Keep its
# fine grain frequencies and discard the painted shapes, shadows and phase.
with Image.open(ART / "architecture_wash_v2.png") as atlas:
    stone = atlas.convert("L").crop((644, 652, 1240, 1248))
    sample = np.asarray(stone.resize((SIZE, SIZE), Image.Resampling.BICUBIC), dtype=float)
residue = sample - gaussian_filter(sample, 6)
window = np.hanning(SIZE)
power = np.abs(np.fft.fft2(residue * window * window[:, None]))**2
grain_response = np.sqrt(gaussian_filter(power, 3, mode="wrap")[:, :SIZE//2+1])
random_phase = np.fft.rfft2(rng.normal(size=(SIZE, SIZE)))
paint_grain = centered(np.fft.irfft2(random_phase * grain_response, s=(SIZE, SIZE)))

# Sedimentary flecks cross the little calcite lenses rather than outlining
# slabs. The ends of a vein disappear where mineral concentration drops.
bedding = .54 * field(47, 28, -18) + .46 * field(24, 9, -31)
threads = field(72, 18, -16) + .24 * field(21, 7, -37) + .06 * field(4, 2)
calcite = np.exp(-((threads - .26) / .087)**2)
calcite *= np.clip((field(39, 28, 16) + .61) * .73, 0, 1)
mineral = .74 * bedding + .32 * field(10, 7, 24) + .17 * paint_grain + .88 * calcite

# Small solution pits have rounded floors; occasional fine elongated scuffs
# cross the field at a shallower angle than the bedding.
seeds = np.maximum(field(1.4, 1.1, 19) - 1.14, 0)
pits = gaussian_filter(seeds, .72, mode="wrap")
wear = field(28, 2.1, 14) + .34 * field(9, 2.4, 6)
scuffs = np.clip(wear - 1.31, 0, 1) * np.clip(field(32, 29) + .35, 0, 1)
sand = .49 * paint_grain + .28 * field(2, 1.2, -11) + .27 * field(.58, .58) - 1.52 * pits
height = .29 * bedding + .23 * field(5.2, 3.4, -19) + .20 * paint_grain - 1.28 * pits - .30 * scuffs

# Keep clear headroom for shader tinting. Height and pigment share the grain
# scale, but a pale calcite vein does not automatically become a raised ridge.
layers = [(.51, .137, mineral), (.50, .126, sand), (.50, .103, height)]
packed = np.stack([mean + gain * np.tanh(centered(data) * .69) for mean, gain, data in layers], axis=-1)
Image.fromarray(np.rint(255 * packed).astype(np.uint8)).save(ART / "limestone_detail.png", optimize=True)
