"""Local preview with byte-range seeking for recorded gameplay."""
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from functools import partial
import re
import sys


class ReviewMedia(SimpleHTTPRequestHandler):
    def send_head(self):
        self.media_bytes = None
        path = Path(self.translate_path(self.path))
        if path.suffix.lower() != '.mp4' or not path.is_file():
            return super().send_head()
        size = path.stat().st_size
        first, last = 0, size-1
        requested = self.headers.get('Range')
        if requested:
            match = re.fullmatch(r'bytes=(\d*)-(\d*)', requested)
            if not match or not any(match.groups()):
                self.send_error(416)
                return None
            a, b = match.groups()
            if a:
                first = int(a)
                if b: last = min(last, int(b))
            else:
                first = max(0, size-int(b))
            if first>last:
                self.send_response(416)
                self.send_header('Content-Range', f'bytes */{size}')
                self.end_headers()
                return None
        handle = path.open('rb')
        handle.seek(first)
        self.media_bytes = last-first+1
        self.send_response(206 if requested else 200)
        self.send_header('Content-Type', 'video/mp4')
        self.send_header('Accept-Ranges', 'bytes')
        self.send_header('Content-Length', str(self.media_bytes))
        self.send_header('Last-Modified', self.date_time_string(path.stat().st_mtime))
        if requested: self.send_header('Content-Range', f'bytes {first}-{last}/{size}')
        self.end_headers()
        return handle

    def copyfile(self, source, output):
        if self.media_bytes is None:
            return super().copyfile(source, output)
        remaining = self.media_bytes
        while remaining:
            block = source.read(min(262144, remaining))
            output.write(block)
            remaining -= len(block)


ThreadingHTTPServer(('127.0.0.1', int(sys.argv[2])), partial(ReviewMedia,directory=sys.argv[1])).serve_forever()
