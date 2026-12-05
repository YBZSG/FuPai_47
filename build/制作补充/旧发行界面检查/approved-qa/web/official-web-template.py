import io
from pathlib import Path
import subprocess
import zipfile

import requests

TOTAL = 1_279_207_690
PUBLIC_URL = "https://github.com/godotengine/godot-builds/releases/download/4.7-stable/Godot_v4.7-stable_export_templates.tpz"
ASSET_URL = "https://api.github.com/repos/godotengine/godot-builds/releases/assets/451173309"
BLOCK = 1_048_576


class RemoteArchive(io.RawIOBase):
    def __init__(self):
        self.pos = 0
        self.session = requests.Session()
        self.url = PUBLIC_URL
        self.fallback_used = False
        self.cache = {}

    def readable(self):
        return True

    def seekable(self):
        return True

    def tell(self):
        return self.pos

    def seek(self, offset, whence=0):
        self.pos = ({0: 0, 1: self.pos, 2: TOTAL}[whence]) + offset
        if self.pos < 0:
            raise OSError("Negative archive offset")
        return self.pos

    def _block(self, start):
        finish = min(TOTAL, start + BLOCK) - 1
        headers = {"Range": f"bytes={start}-{finish}", "Accept-Encoding": "identity"}
        response = self.session.get(self.url, headers=headers, timeout=30, stream=True)
        expected = f"bytes {start}-{finish}/{TOTAL}"
        if (response.status_code != 206 or response.headers.get("Content-Range") != expected) and not self.fallback_used:
            response.close()
            self.fallback_used = True
            token = subprocess.check_output(["gh", "auth", "token"], text=True).strip()
            response = self.session.get(
                ASSET_URL,
                headers={**headers, "Accept": "application/octet-stream", "Authorization": f"Bearer {token}"},
                timeout=30, stream=True,
            )
        try:
            if response.status_code != 206 or response.headers.get("Content-Range") != expected:
                raise OSError(f"Expected exact byte range from official Godot asset, got HTTP {response.status_code}")
            self.url = response.url
            data = response.content
        finally:
            response.close()
        if len(data) != finish - start + 1:
            raise OSError("Incomplete range")
        self.cache[start] = data
        return data

    def read(self, count=-1):
        limit = TOTAL if count < 0 else min(TOTAL, self.pos + count)
        chunks = []
        while self.pos < limit:
            start = (self.pos // BLOCK) * BLOCK
            lower = self.pos - start
            upper = min(BLOCK, limit - start)
            data = self.cache[start] if start in self.cache else self._block(start)
            chunks.append(data[lower:upper])
            self.pos = start + upper
        return b"".join(chunks)


destination = Path(r"H:\FuPai-Release-0.5.2\exporter\editor_data\export_templates\4.7.stable")
with zipfile.ZipFile(RemoteArchive()) as archive:
    names = [name for name in archive.namelist() if name.endswith("web_nothreads_release.zip")]
    if len(names) != 1:
        raise RuntimeError(f"Unable to resolve the single-thread Web template: {names}")
    content = archive.read(names[0])
    with zipfile.ZipFile(io.BytesIO(content)) as template:
        if template.testzip() is not None:
            raise RuntimeError("Bad CRC in Web template")
        print("Verified official template:", ", ".join(template.namelist()))
    path = destination / Path(names[0]).name
    path.write_bytes(content)
    print(path, len(content))
