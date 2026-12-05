from pathlib import Path
from zipfile import ZipFile
import os,json,subprocess,hashlib,base64
k=os.environ['KIND'];j=json.loads(Path('expected.json').read_text())[k];repo=os.environ['GITHUB_REPOSITORY'];d=Path(os.environ['RUNNER_TEMP']);p=d/j['name']
subprocess.run(['gh','release','download','v0.5.4','--pattern',p.name,'--dir',str(d),'--repo',repo],check=True)
with p.open('rb') as f:assert hashlib.file_digest(f,'sha256').hexdigest()==j['sha']
assert p.stat().st_size==j['size']
with ZipFile(p) as z:
 expanded=sum(i.file_size for i in z.infolist());assert expanded==j['expanded']
 if k=='H5.zip':assert max(expanded,j['size'])<1000000000
 rows={}
 for n,h in j['files'].items():
  b=z.read(n);assert hashlib.sha256(b).hexdigest()==h
  body=json.dumps({'content':base64.b64encode(b).decode(),'encoding':'base64'}).encode()
  obj=json.loads(subprocess.check_output(['gh','api','--method','POST','repos/'+repo+'/git/blobs','--input','-'],input=body))
  rows[n]={'git':obj['sha'],'sha256':h,'size':len(b)}
  print('RESTORED',n,len(b),h)
 print('CLOUD_RECOVERY',k,j['size'],expanded)
 name='recovered-'+k+'.json'
 content=base64.b64encode(json.dumps(rows,ensure_ascii=False).encode()).decode()
 payload=json.dumps({'message':'Record download verification for '+k,'content':content,'branch':'cde/verify-054-downloads'}).encode()
 import time
 for i in range(6):
  res=subprocess.run(['gh','api','--method','PUT','repos/'+repo+'/contents/'+name,'--input','-'],input=payload,stdout=subprocess.DEVNULL)
  if not res.returncode:break
  time.sleep(3*(i+1))
 else:raise RuntimeError(name)
