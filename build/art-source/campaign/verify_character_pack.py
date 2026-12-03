"""Compare the imported character resources in a Godot 4.7 PCK, Windows EXE or Android APK with the game project."""
import argparse
import hashlib
import re
import struct
import zipfile
from pathlib import Path


def runtime_files(project, android):
    base = Path("assets/world/campaign")
    sources = [base / (actor + ".glb") for actor in (
        "pole", "captain", "stockade_guard", "night_swordsman", "porter", "child",
    )]
    sources.extend(Path("assets/world/hunyuan") / name for name in ("rider.glb", "hermit.glb"))
    sources.append(Path("assets/art/story/face_masks/hermit_neck.png"))
    campaign = (project / "scenes/gameplay/CampaignActor.gd").read_text("utf-8")
    river = (project / "scenes/gameplay/BridgePorter.gd").read_text("utf-8")
    mask_table = campaign.split("const FACE_MASKS := {", 1)[1].split("}", 1)[0]
    bindings = dict(re.findall(r'"(\w+)":\s*preload\("res://([^"]+\.png)"\)', mask_table))
    sources.extend(Path(bindings[role]) for role in ("pole", "captain", "stockade_guard", "knife", "general"))
    for role in ("porter", "child"):
        match = re.search(rf'preload\("res://([^"]*/{role}\.png)"\)', river)
        if match is None:
            raise ValueError(f"Cannot locate the runtime mask for {role}")
        sources.append(Path(match.group(1)))

    skin = (project / "scenes/gameplay/FigureSkin.gd").read_text("utf-8")
    fold_table = skin.split("const CLOTH_FOLDS := {", 1)[1].split("}", 1)[0]
    folds = dict(re.findall(r'"(\w+)":\s*preload\("res://([^"]+\.png)"\)', fold_table))
    sources.extend(Path(folds[role]) for role in
                   ("pole", "captain", "stockade_guard", "knife", "general", "thrower", "carrier", "porter", "child"))
    sources.extend(base / filename for filename in (
        "pole_poleman_albedo.jpg", "pole_poleman_relief.png",
        "stockade_guard_guard_dye.jpg", "stockade_guard_guard_normal.png",
    ))
    format_key = "etc2" if android else "s3tc"
    expected = {}
    for source in sources:
        descriptor = (project / source.with_suffix(source.suffix + ".import")).read_text("utf-8")
        path = re.search(rf'^path(?:\.{format_key})?="res://([^"]+)"', descriptor, re.MULTILINE)
        if path is None:
            raise ValueError(f"Missing {format_key} runtime import for {source}")
        resource = path.group(1)
        expected[resource] = (source, hashlib.md5((project / resource).read_bytes()).digest())
    return expected


def packed_files(path, expected):
    result = {}
    with path.open("rb") as stream:
        start = 0
        if stream.read(4) != b"GDPC":
            stream.seek(-12, 2)
            size, magic = struct.unpack("<Q4s", stream.read(12))
            if magic != b"GDPC":
                raise ValueError(f"No embedded PCK in {path}")
            start = stream.tell() - 12 - size

        stream.seek(start)
        magic, version, major, minor, _, flags, data, directory = struct.unpack("<4s5I2Q", stream.read(40))
        if (magic, version, major, flags) != (b"GDPC", 4, 4, 2):
            raise ValueError(f"Unsupported PCK header {magic!r}, revision {version}, engine {major}.{minor}, flags {flags}")
        stream.seek(start + directory)
        count, = struct.unpack("<I", stream.read(4))
        for _ in range(count):
            length, = struct.unpack("<I", stream.read(4))
            name = stream.read(length).rstrip(b"\0").decode()
            offset, size, stored_digest, _ = struct.unpack("<QQ16sI", stream.read(36))
            if name not in expected:
                continue
            position = stream.tell()
            stream.seek(start + data + offset)
            digest = hashlib.md5(stream.read(size)).digest()
            if digest != stored_digest:
                raise ValueError(f"Resource disagrees with the PCK directory digest: {name}")
            result[name] = digest
            stream.seek(position)
    return result


def verify(package, project):
    android = package.suffix.lower() == ".apk"
    expected = runtime_files(project, android)
    if android:
        with zipfile.ZipFile(package) as archive:
            names = set(archive.namelist())
            result = {
                key: hashlib.md5(archive.read("assets/" + key)).digest()
                for key in expected if "assets/" + key in names
            }
    else:
        result = packed_files(package, expected)

    passed = 0
    for key, (source, wanted) in expected.items():
        actual = result.get(key)
        if actual == wanted:
            passed += 1
            status = "OK"
        elif actual is None:
            status = "MISSING"
        else:
            status = f"DIFFERENT ({actual.hex()} vs {wanted.hex()})"
        print(f"  {source.as_posix()}  {status}")
    print(f"{package.name}: {passed}/{len(expected)}")
    return passed == len(expected)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("packages", type=Path, nargs="+")
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[3])
    args = parser.parse_args()
    results = [verify(package, args.project) for package in args.packages]
    raise SystemExit(0 if all(results) else 1)
