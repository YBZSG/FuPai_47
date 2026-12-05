from copy import copy
from hashlib import file_digest
import json
from pathlib import Path
from runpy import run_path
import shutil
import subprocess
from zipfile import ZIP_DEFLATED, ZipFile


qa = Path(__file__).parent
repo = qa.parents[1] / 'source'
artifact = qa.parents[1] / '0.5.2' / 'artifacts'
transfer = qa / 'transfer-files'
out = qa / 'corrected-artifacts'
transfer.mkdir(exist_ok=True)
out.mkdir(exist_ok=True)


def sha(path):
    with path.open('rb') as f:
        return file_digest(f, 'sha256').hexdigest()


def changed_zip(name, changes):
    old = artifact / name
    ready = out / name
    shutil.copyfile(old, ready)
    with ZipFile(ready, 'a', ZIP_DEFLATED, compresslevel=5) as archive:
        prefix = archive.start_dir
        for path, data in changes.items():
            if path in archive.NameToInfo:
                entry = archive.NameToInfo.pop(path)
                archive.filelist.remove(entry)
                new = copy(entry)
            else:
                new = path
            archive.writestr(new, data, compress_type=ZIP_DEFLATED, compresslevel=5)
    with ZipFile(ready) as archive:
        assert archive.testzip() is None
        assert all(archive.read(path) == data for path, data in changes.items())
    delta = transfer / name.replace('.zip', '.append')
    with ready.open('rb') as f:
        f.seek(prefix)
        delta.write_bytes(f.read())
    return dict(
        current=name, temporary=name.replace('.zip', '-ready.zip'), prefix=prefix,
        patch=delta.name, before=sha(old), after=sha(ready), size=ready.stat().st_size,
    )


with ZipFile(artifact / 'FuPai-0.5.2-H5.zip') as archive:
    launcher = qa / 'serve' / 'index.js'
    launcher.write_bytes(archive.read('index.js'))
run_path(str(repo / 'tools/export_web.py'))['fix_web_audio_reset'](launcher)
h5 = changed_zip('FuPai-0.5.2-H5.zip', {'index.js': launcher.read_bytes()})
with ZipFile(out / h5['current']) as archive:
    raw_size = sum(entry.file_size for entry in archive.infolist())
assert max(h5['size'], raw_size) < 1_000_000_000, (h5['size'], raw_size)

paths = subprocess.check_output(['git', 'diff', '--name-only', '-z', '9b1a234', 'HEAD'], cwd=repo)
changes = {}
for path in paths.decode().split('\0'):
    if path:
        changes[path] = subprocess.check_output(['git', 'show', f'HEAD:{path}'], cwd=repo)
godot = changed_zip('FuPai-0.5.2-Godot-source.zip', changes)
(transfer / 'artifacts.json').write_text(json.dumps([h5, godot], indent=2), encoding='utf-8')
print(f'H5 extracted: {raw_size:,} bytes')
print(json.dumps([h5, godot], indent=2))
