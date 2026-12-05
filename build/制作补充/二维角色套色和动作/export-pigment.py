import subprocess,sys
from pathlib import Path
q=Path(__file__).parent/'pigment'
src=Path('H:/FuPai-CastFix-20261205/project')
tool=Path('H:/FuPai-Release-0.5.2/exporter/Godot.exe')
def run(name,args):
    print(name,flush=True)
    with open(q/(name+'.log'),'w',encoding='utf-8') as f:
        r=subprocess.run([str(tool),'--headless','--path',str(src),*args],cwd=src,stdout=f,stderr=subprocess.STDOUT)
    print(name,r.returncode,flush=True)
    if r.returncode: sys.exit(r.returncode)
run('import',['--import'])
run('windows',['--export-release','Windows',str(q/'package'/'符拍.exe')])
run('android',['--export-release','Android',str(q/'package'/'符拍.apk')])
