from pathlib import Path
import subprocess as sp,numpy as np,scipy.signal as sig
p=Path(__file__).parent
for id in 'valley bridge stockade lantern watergate beacons standby'.split():
 row=[]
 for f in sorted(p.glob(id+'-*.pcm')):
  _,ms,r=f.stem.split('-');ms,r=int(ms),int(r);sec=ms/1000
  ref=np.frombuffer(sp.check_output(['ffmpeg','-v','error','-i',f'assets/audio/{id}.mp3','-ss','%.6f'%(sec-.24),'-t','1.14','-ar',str(r),'-ac','2','-f','f32le','-']),'f4').reshape(-1,2).mean(axis=1)
  play=np.fromfile(f,'<f4').reshape(-1,2).mean(axis=1);play=play[round(.04*r):round(.58*r)]
  cc=sig.correlate(ref,play,mode='valid',method='fft');k=np.argmax(cc); shift=(k/r-.28)*1000;c=cc[k]/(np.linalg.norm(play)*np.linalg.norm(ref[k:k+len(play)]));row.append((sec,round(shift,1),round(float(c),3)))
 print(id,sorted(row))
