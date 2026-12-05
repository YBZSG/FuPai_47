from pathlib import Path
from zipfile import ZipFile,ZipInfo
import os,sys,subprocess,json,hashlib,shutil
root=Path.cwd();k=os.environ['KIND'];j=json.loads((root/'files.json').read_text())[k];out=Path(os.environ['RUNNER_TEMP'])/'restore';out.mkdir(exist_ok=True)
repo=os.environ['GITHUB_REPOSITORY'];base=out/j['baseName'];result=out/j['name']
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def package(path,rows,reader):
 with ZipFile(path,'w') as z:
  for name,date,typ,attr,system in rows:
   i=ZipInfo(name,tuple(date));i.compress_type=typ;i.external_attr=attr;i.create_system=system;i._compresslevel=5
   with reader(name) as f,z.open(i,'w') as dest:shutil.copyfileobj(f,dest,2**20)
def verify(p,row):
 assert p.stat().st_size==row['size'] and sha(p)==row['sha'],(p,p.stat().st_size,sha(p))
def upload(p):
 subprocess.run(['gh','release','upload','v0.5.4','--repo',repo,str(p)],check=True)
subprocess.run(['gh','release','download','v0.5.3','--repo',repo,'--pattern',j['baseName'],'--dir',str(out)],check=True)
assert sha(base)==j['baseSha']
parts=json.loads((root/'parts.json').read_text())
def join(name):
 dest=out/name
 with dest.open('wb') as w:
  for chunk in parts[name]:
   with (root/chunk).open('rb') as f:shutil.copyfileobj(f,w,2**20)
 return dest
patch=join(j['patch']);assert sha(patch)==j['patchSha']
if k=='H5.zip':
 with ZipFile(base) as older,ZipFile(join('H5-side.zip')) as side:
  old=out/'old.pck';new=out/'new.pck'
  with older.open('index.pck') as f,old.open('wb') as w:shutil.copyfileobj(f,w,2**20)
  subprocess.run(['xdelta3','-d','-s',old,patch,new],check=True)
  def read(n):
   if n=='index.pck':return new.open('rb')
   return (side if n in side.namelist() else older).open(n)
  package(result,j['zipInfo'],read)
elif 'segments' in j:
 with base.open('rb') as a,patch.open('rb') as b,result.open('wb') as dest:
  for source,start,length in j['segments']:
   f=a if source=='o' else b;f.seek(start)
   while length:
    block=f.read(min(2**20,length))
    assert block;dest.write(block);length-=len(block)
else:subprocess.run(['xdelta3','-d','-s',base,patch,result],check=True)
verify(result,j);upload(result)
if 'zip' in j:
 z=j['zip'];p=out/z['name'];package(p,z['zipInfo'],lambda _:result.open('rb'));verify(p,z);upload(p)
