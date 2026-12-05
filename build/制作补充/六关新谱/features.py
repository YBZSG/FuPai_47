import numpy as np, scipy.ndimage as nd, scipy.signal as sig, subprocess as sp, pathlib, os
WORK=pathlib.Path(__file__).parent
SRC=pathlib.Path.home()/'Downloads/符拍BGM/符拍BGM'
FPS=200
def features(song):
 a=np.frombuffer(sp.check_output(['ffmpeg','-v','error','-i',str(song),'-ac','1','-ar','16000','-f','f32le','-']),dtype='<f4')
 hop=80
 padded=np.pad(a,(512,512)); frames=np.lib.stride_tricks.sliding_window_view(padded,1024)[::hop]
 mag=np.abs(np.fft.rfft(frames*np.hanning(1024), axis=-1)).astype('f4')
 bounds=np.unique(np.round(np.geomspace(2,500,54)).astype(int))
 band=np.stack([np.sqrt((mag[:,i:j]**2).mean(axis=1)) for i,j in zip(bounds[:-1],bounds[1:])],axis=0)
 amp=np.log1p(band*3)
 flux=np.maximum(amp[:,2:] - amp[:,:-2],0)
 flux=np.pad(flux,((0,0),(2,0)))
 weights=[(0,7),(7,17),(17,32),(32,len(flux))]
 splits=np.stack([flux[l:r].mean(axis=0) for l,r in weights])
 norm=nd.gaussian_filter1d(splits,180,axis=-1)
 on=splits/(norm+np.median(norm,axis=1)[:,None]*.28+.002)
 on=np.minimum(on,10)
 # Center STFT frames; positive flux slightly precedes the actual attack.
 env=on.T@np.array([.35,.18,.22,.25])
 amp2=np.stack([band[l:r].mean(axis=0) for l,r in weights])
 return on,env,amp2,amp, len(a)/16000
for f in sorted(SRC.glob('*.mp3')):
 on,env,amp,log,ln=features(f);name=f.name[0] if f.name[0].isdigit() else 'menu'
 np.savez_compressed(WORK/(name+'.npz'),on=on.astype('f4'),env=env.astype('f4'),amp=amp.astype('f4'),log=log[:,::5].astype('f4'),length=ln)
 print(f.name,round(ln,3),flush=True)
 for pos in np.arange(0,ln-4,10):
  row=on[:,round(pos*FPS):round((pos+12)*FPS)]; ac=np.zeros(360)
  for i,x in enumerate(row):
   x=x-np.mean(x); ac+=sig.correlate(x,x,mode='full',method='fft')[len(x)-1:len(x)-1+360]/max(1,x@x)*[.38,.18,.22,.22][i]
  pp=sig.find_peaks(ac)[0]; pp=pp[(pp>=56)&(pp<=180)];pp=pp[np.argsort(-ac[pp])][:4]
  print(int(pos), ' '.join('%4.1f/%.2f'%(60*FPS/t,ac[t]) for t in pp),end=' | ')
 print(flush=True)
