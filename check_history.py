from pathlib import Path
from zipfile import ZipFile
import os,json,subprocess,tempfile,hashlib,base64
repo=os.environ['GITHUB_REPOSITORY']
for name,a in json.loads(Path('history-check.json').read_text('utf8')).items():
 with tempfile.TemporaryDirectory() as directory:
  p=Path(directory)/name
  subprocess.run(['gh','release','download','archive-early-builds-20261205','--repo',repo,'--pattern',name,'--dir',directory],check=True)
  with p.open('rb') as f:assert hashlib.file_digest(f,'sha256').hexdigest()==a['sha256']
  assert p.stat().st_size==a['bytes']
  with ZipFile(p) as z,z.open(a['member']) as f:assert hashlib.file_digest(f,'sha256').hexdigest()==a['member_sha']
  print('RESTORED',name,a['member'],a['member_sha'],flush=True)
  if name.endswith('Recovery-Index.zip'):
   with ZipFile(p) as z:assert len(json.loads(z.read('还原索引.json'))['files'])==2275 and z.testzip() is None
   with p.open('rb') as f:
    while chunk:=f.read(3*1024*1024):
     h=hashlib.sha1(b'blob '+str(len(chunk)).encode()+b'\0'+chunk).hexdigest()
     req=json.dumps(dict(content=base64.b64encode(chunk).decode(),encoding='base64')).encode()
     j=json.loads(subprocess.check_output(['gh','api','--method','POST','repos/'+repo+'/git/blobs','--input','-'],input=req))
     assert j['sha']==h
