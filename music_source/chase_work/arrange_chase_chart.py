"""Place gameplay phrases against the mastered instrumental beat grid."""
import json
from pathlib import Path

ROOT = Path("F:/音游/FuPai_47")
TARGET = ROOT / "data/charts/endless_chasing_boat.json"
PHRASES = [
    ("开闸追舟", 0, 8000), ("第一渡 · 水门石街", 8000, 32000),
    ("第二渡 · 连桥河段", 32000, 64000), ("第三渡 · 浮桥关口", 64000, 112000),
    ("灯港", 112000, 120000),
]
DIRECTIONS = ["right", "up", "left", "down"]

def leg(level):
    notes = []
    phrases = []

    def note(at, direction, source="shore", *, kind="note", enemy="grunt", **kwargs):
        notes.append({"type": kind, "time_ms": at, "dir": direction, "enemy_type": enemy,
                      "chase_source": source, **kwargs})

    def action(at, act, direction, **kwargs):
        note(at, direction, "", enemy="chase_mark", chase_action=act, **kwargs)

    def rescue(at, direction, role, label):
        action(at, "", direction, rescue_role=role, rescue_label=label)

    def rhythm(at, name, offsets, source, start=0):
        ids = []
        for i, offset in enumerate(offsets):
            note(at + offset, DIRECTIONS[(start + i + level) % 4], source)
            ids.append(at + offset)
        phrases.append({"rhythm": name, "input_ms": ids})

    def hold(at, length, source, direction="right", tail="up"):
        note(at, direction, source, kind="hold", enemy="elite", end_note_dir=tail, duration_ms=length)

    def parry(at, offsets, source, named=False):
        note(at, "right", source, kind="parry", enemy="archer", duration_ms=offsets[-1], volley_offsets_ms=offsets)
        if named:
            phrases.append({"rhythm": "三三二", "input_ms": [at + n for n in offsets]})

    def slash(at, offsets, source, named=False, *, silver=False):
        note(at, "right", source, kind="slash", enemy="elite", duration_ms=offsets[-1] + 500,
             sub_hits=[{"offset_ms": offset, "dir": DIRECTIONS[(i+level+1)%4]} for i, offset in enumerate(offsets)],
             roll_offsets_ms=offsets, fever_max_taps=8, keep_silver=silver)
        if named:
            phrases.append({"rhythm": "半拍双击", "input_ms": [at + n for n in offsets]})

    action(2000, "vault", "right", grace_tutorial=level == 0)
    note(5750, "left", "rear", chase_action="counter", grace_tutorial=level == 0)
    rhythm(6000, "隔拍落脚", [0, 1000], "rear")
    hold(8500, 1250 if level else 1500, "shore")
    rhythm(12000, "后半拍", [250, 1000], "bridge", start=1)
    rescue(15000, "right", "main", "上游跳板")
    action(17750, "choice", "right")
    rhythm(20000 if level != 2 else 22000, "四拍连步", [0, 500, 1000, 1500], "rear", start=2)
    if level == 2:
        parry(24500, [0, 500, 1000], "bridge")
    else:
        slash(24000, [0, 500, 750, 1500], "bridge", True, silver=True)
    rhythm(26000, "跨小节抢拍", [1750, 2500], "bridge")
    rescue(30500, "left", "optional", "下游提灯孩童")
    action(31500, "board", "up")

    parry(34000, [0, 750, 1500], "bridge", True)
    rhythm(38000, "四拍连步", [0, 500, 1000, 1500], "shore", start=1)
    rescue(42500, "right", "main", "石桥渡口")
    slash(46000, [0, 500, 750, 1500], "boat", True)
    action(49750, "choice", "right")
    hold(52000, 1250 + level*250, "boat", "down", "up")
    rhythm(56000, "后半拍", [250, 1000], "bridge")
    rescue(59000, "left", "optional", "桥尾石阶")
    action(63500, "board", "up")

    rhythm(66000, "跨小节抢拍", [1750, 2500], "bridge", start=3)
    parry(70000, [0, 750, 1500], "bridge", True)
    rhythm(74000, "四拍连步", [0, 500, 1000, 1500], "rear", start=1)
    hold(78000, 1500, "shore", "up", "left")
    rescue(82000, "right", "main", "浮桥外台")
    slash(86000, [0, 500, 750, 1500] if level != 2 else [0, 375, 750, 1500], "boat",
          named=level != 2, silver=level == 2)
    if level:
        rhythm(90000, "后半拍", [250, 1000], "boat")
    else:
        rhythm(90000, "隔拍落脚", [0, 1000], "shore", start=2)
    action(93750, "choice", "right")
    parry(96000 if level != 1 else 96500, [0, 750, 1500], "boat", True)
    rhythm(100000, "四拍连步", [0, 500, 1000, 1500], "bridge")
    note(103750, "left", "bridge", chase_action="counter")
    rhythm(104000, "跨小节抢拍", [1750, 2500], "bridge", start=2)
    rescue(108500, "left", "optional", "浮桥最后一人")
    action(111500, "board", "up")
    notes.sort(key=lambda n: n["time_ms"])
    for i, cue in enumerate(notes, 1):
        cue["id"] = (level + 1) * 1000 + i
    return notes, phrases


chart = {
    "song_id": "endless_chasing_boat",
    "title": "追舟",
    "bpm": 120,
    "audio_path": "res://assets/audio/chasing_boat.ogg",
    "audio_offset_ms": 0,
    "phrases": [{"id": f"pier_{i}", "name": name, "start_ms": a, "end_ms": b}
                for i, (name, a, b) in enumerate(PHRASES)],
    "speed_segments": [
        {"start_ms": t, "move_speed": speed, "camera_anchor_x": .34}
        for t, speed in [(0, 378), (8000, 389), (32000, 403), (56000, 375),
                         (64000, 400), (84000, 420), (112000, 326)]
    ],
    "route": [[0, "dock", 0], [8000, "quay", 0], [31200, "bridge", 0],
              [48000, "dock", 0], [64000, "quay", 0], [82000, "bridge", 0],
              [100000, "dock", 0], [112000, "quay", 0]],
    "chase_depth": [[10400, 12900, 31700, 33900], [38200, 41100, 53500, 56000],
                    [79800, 82700, 111750, 114000]],
    "notes": [],
    "legs": {},
    "rhythm_patterns": {},
}
for n in range(3):
    key = f"leg_{n+1}"
    chart["legs"][key], chart["rhythm_patterns"][key] = leg(n)

def block(data):
    return ",\n".join("      " + json.dumps(d, ensure_ascii=False, separators=(", ", ": ")) for d in data)

formatted = json.dumps({k: v for k, v in chart.items() if k not in ["legs", "rhythm_patterns"]}, ensure_ascii=False, indent=2)
with TARGET.open("w", encoding="utf8") as handle:
    handle.write(formatted[:-2] + ',\n  "legs": {\n')
    handle.write(",\n".join(f'    "{k}": [\n{block(v)}\n    ]' for k, v in chart["legs"].items()))
    handle.write('\n  },\n  "rhythm_patterns": {\n')
    handle.write(",\n".join(f'    "{k}": [\n{block(v)}\n    ]' for k, v in chart["rhythm_patterns"].items()))
    handle.write("\n  }\n}\n")
