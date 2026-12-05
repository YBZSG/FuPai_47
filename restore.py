from pathlib import Path
from hashlib import sha256
from zipfile import ZipFile
import json,os,subprocess,shutil
for a in json.loads(Path('manifest.json').read_text()):
 p=Path(os.environ['RUNNER_TEMP'])/a['name'];h=sha256()
 with p.open('wb') as dest:
  for n in a['parts']:
   b=Path(n).read_bytes();dest.write(b);h.update(b)
 assert h.hexdigest()==a['sha256'] and p.stat().st_size==a['size']
 with ZipFile(p) as z:
  assert z.testzip() is None
  m=json.loads(z.read('SHA256.json'))
  for n,sha in m.items():
   assert sha256(z.read(n)).hexdigest()==sha,n
 subprocess.run(['gh','release','upload','archive-early-builds-20261205','--repo',os.environ['GITHUB_REPOSITORY'],str(p)],check=True)
 print(p.name,a['size'],a['sha256'],flush=True)
