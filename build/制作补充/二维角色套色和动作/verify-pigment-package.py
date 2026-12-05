from pathlib import Path
import os,subprocess,time,sys
q=Path(__file__).parent
out=q/'pigment'
exe=out/'package'/'符拍.exe'
for n in range(70):
    if exe.is_file(): break
    time.sleep(1)
else: raise RuntimeError('Windows export not ready')
tool=Path('F:/音游/Godot_v4.7-stable_win64.exe')
def run(name,script,extra,args):
    profile=q/'profiles'/('pigment-'+name)
    profile.mkdir(exist_ok=True)
    log=out/(name+'.log')
    command=[str(tool),'--main-pack',str(exe),'--audio-driver','Dummy','--resolution','1280x720','--position','-2400,-1800','--fixed-fps','60','--log-file',str(log),*extra,'--script',str(q/script),*args]
    with open(out/(name+'-stdout.txt'),'w',encoding='utf8') as f:
        p=subprocess.run(command,stdout=f,stderr=subprocess.STDOUT,env={**os.environ,'APPDATA':str(profile)},timeout=115)
    msg=log.read_text(encoding='utf8',errors='replace')
    print(name,p.returncode,[s for s in msg.splitlines() if 'FILM_END' in s or 'FIGHT_DONE' in s],flush=True)
    if p.returncode or ('FIGHT_DONE samples=24 errors=0' if name=='fight' else 'FILM_END') not in msg:
        raise RuntimeError(log)
run('fight','painted-fight.gd',[],['--',str(out/'game')])
run('film','record-paper.gd',['--write-movie',str(out/'painted.avi')],[])
subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-i',str(out/'painted.avi'),'-c:v','libx264','-preset','medium','-crf','17','-pix_fmt','yuv420p','-c:a','aac','-b:a','192k','-movflags','+faststart',str(out/'painted.mp4')],check=True)
