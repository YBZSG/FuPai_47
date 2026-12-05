import hashlib
import os
import subprocess
import sys
from pathlib import Path, PurePosixPath
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile, ZipInfo

source = Path(r"H:\FuPai-Release-0.5.2\source")
output = Path(__file__).parent / "source-archive"
commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=source, text=True).strip()
tree = subprocess.check_output(["git", "ls-tree", "-r", "-l", "-z", commit], cwd=source)
entries = []
for entry in tree.split(b"\0"):
    if not entry:
        continue
    facts, raw_name = entry.split(b"\t", 1)
    mode, kind, oid, size = facts.decode().split()
    name = raw_name.decode("utf-8")
    if kind != "blob" or mode not in {"100644", "100755"} or ".." in PurePosixPath(name).parts:
        raise ValueError(f"Unexpected file entry {name}")
    entries.append((name, oid, int(size), mode))

already_compressed = {".zip", ".mp4", ".ogg", ".ogv", ".jpg", ".jpeg", ".webp"}
for category in ("Godot",):
    chosen = [item for item in entries if item[0].startswith("build/") == (category == "Art")]
    path = output / f"FuPai-0.5.2-{category}-source.zip"
    partial = path.with_suffix(".partial.zip")
    if path.exists():
        raise FileExistsError(path)
    with subprocess.Popen(["git", "cat-file", "--batch"], cwd=source, stdin=subprocess.PIPE, stdout=subprocess.PIPE) as git:
        with ZipFile(partial, "w", compression=ZIP_DEFLATED, compresslevel=3) as archive:
            for name, oid, size, mode in chosen:
                git.stdin.write(oid.encode() + b"\n")
                git.stdin.flush()
                header = git.stdout.readline().split()
                if len(header) != 3 or int(header[2]) != size:
                    raise ValueError(f"Unexpected Git blob for {name}")
                info = ZipInfo(name, (2026, 12, 5, 12, 0, 0))
                info.external_attr = int(mode, 8) << 16
                info.compress_type = ZIP_STORED if PurePosixPath(name).suffix.lower() in already_compressed else ZIP_DEFLATED
                info.compress_level = 3
                if size <= 256:
                    content = git.stdout.read(size)
                    if content.startswith(b"version https://git-lfs.github.com/spec/v1\n"):
                        fields = dict(line.split(" ", 1) for line in content.decode().strip().splitlines())
                        target = source / name
                        with target.open("rb") as stream:
                            actual = hashlib.file_digest(stream, "sha256").hexdigest()
                        if target.stat().st_size != int(fields["size"]) or actual != fields["oid"].removeprefix("sha256:"):
                            raise ValueError(f"Git LFS object mismatch for {name}")
                        archive.write(target, name, compress_type=info.compress_type, compresslevel=3)
                    else:
                        archive.writestr(info, content)
                else:
                    with archive.open(info, "w") as entry:
                        remaining = size
                        while remaining:
                            chunk = git.stdout.read(min(remaining, 2 * 1024 * 1024))
                            if not chunk:
                                raise EOFError(name)
                            entry.write(chunk)
                            remaining -= len(chunk)
                if git.stdout.read(1) != b"\n":
                    raise ValueError(f"Invalid Git payload boundary for {name}")
        git.stdin.close()
        if git.wait():
            raise RuntimeError("Git blob reader failed")
    with ZipFile(partial) as archive:
        if set(archive.namelist()) != {item[0] for item in chosen} or archive.testzip() is not None:
            raise ValueError(f"Source archive failed validation: {partial}")
    if partial.stat().st_size >= 2 * 1024**3:
        raise ValueError(f"Source archive exceeds GitHub asset size limit: {partial}")
    partial.rename(path)
    print(f"{path.name} from {commit[:7]}: {len(chosen)} exact tagged files, {path.stat().st_size:,} bytes", flush=True)




