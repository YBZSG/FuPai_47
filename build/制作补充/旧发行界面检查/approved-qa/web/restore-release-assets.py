from hashlib import file_digest
import json
import os
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZipFile


def sha(path):
    with path.open('rb') as stream:
        return file_digest(stream, 'sha256').hexdigest()


control = Path(__file__).parent
assets = json.loads((control / 'artifacts.json').read_text())
repo = os.environ['GITHUB_REPOSITORY']
with TemporaryDirectory() as directory:
    scratch = Path(directory)
    for asset in assets:
        name = asset['current']
        subprocess.run(['gh', 'release', 'download', 'v0.5.2', '--repo', repo, '--pattern', name,
                        '--dir', directory], check=True)
        older = scratch / name
        if sha(older) != asset['before']:
            raise ValueError(f'Unexpected draft data for {name}')
        with older.open('r+b') as target, (control / asset['patch']).open('rb') as tail:
            target.truncate(asset['prefix'])
            target.seek(asset['prefix'])
            shutil.copyfileobj(tail, target)
        if older.stat().st_size != asset['size'] or sha(older) != asset['after']:
            raise ValueError(f'Mismatch while rebuilding {name}')
        with ZipFile(older) as archive:
            if archive.testzip() is not None:
                raise ValueError(f'Invalid ZIP for {name}')
        ready = older.rename(scratch / asset['temporary'])
        subprocess.run(['gh', 'release', 'upload', 'v0.5.2', '--repo', repo, str(ready)], check=True)
        print(f'Uploaded {ready.name} ({asset["size"]:,} bytes, SHA-256 {asset["after"]})', flush=True)
