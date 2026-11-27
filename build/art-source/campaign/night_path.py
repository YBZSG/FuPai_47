"""Shared arc-length route: Blender XY becomes Godot X/-Z, metres."""
import json
from math import cos, sin, pi
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[3]
CHART = json.loads((PROJECT / 'data/charts/lantern.json').read_text(encoding='utf-8-sig'))
STEP = .10
TURNS = [(24, 30, pi/2), (34, 40, pi), (64, 72, 1.5*pi),
         (96, 102, 2*pi), (106, 112, 2.5*pi)]


def distance(seconds):
    result = 0.
    segments = CHART['speed_segments']
    for i, segment in enumerate(segments):
        start = segment['start_ms']*.001
        end = segments[i+1]['start_ms']*.001 if i+1 < len(segments) else seconds
        result += max(0., min(seconds, end)-start)*segment['move_speed']*.01
    return result


def heading(s):
    angle = 0.
    for start, end, target in TURNS:
        a, b = distance(start), distance(end)
        if s < a:
            break
        u = max(0., min(1., (s-a)/(b-a)))
        angle += (target-angle)*u*u*u*(u*(u*6-15)+10)
        if s < b:
            break
    return angle


def make_samples():
    x = y = 0.
    samples = [[x, y, 0.]]
    for i in range(1, int((distance(120)+25)/STEP)+2):
        angle = heading((i-.5)*STEP)
        x += cos(angle)*STEP
        y += sin(angle)*STEP
        samples.append([round(x, 6), round(y, 6), heading(i*STEP)])
    return samples


SAMPLES = make_samples()


def at(s, offset=0.):
    slot = max(0., min(len(SAMPLES)-1.001, s/STEP))
    i = int(slot)
    u = slot-i
    x, y, angle = [SAMPLES[i][k]*(1-u)+SAMPLES[i+1][k]*u for k in range(3)]
    if s < 0:
        x += s
    return x-sin(angle)*offset, y+cos(angle)*offset, angle


def save_route():
    target = PROJECT/'assets/world/campaign/night_path.json'
    target.write_text(json.dumps({'step': STEP, 'samples': SAMPLES}, separators=(',', ':')), encoding='utf-8')


if __name__ == '__main__':
    save_route()
    print('NIGHT_PATH', len(SAMPLES), 'length', distance(120))
    for t in (0, 16, 24, 32, 48, 64, 80, 96, 112, 120):
        print(t, tuple(round(v, 2) for v in at(distance(t))))
