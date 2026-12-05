from pathlib import Path
import subprocess as sp,numpy as np, scipy.ndimage as nd,scipy.signal as sig,json,os
P=Path(__file__).parent
ids='valley bridge stockade lantern watergate beacons'.split(); clips=[]
for i,id in enumerate(ids):
 d=json.load(open(f'data/charts/{id}.json',encoding='utf8')); ns=d['notes']; bars=np.array(d['bar_starts_ms'])
 track=Path('assets/audio')/f'{id}.mp3'; rate=24000; hop=60
 a=np.frombuffer(sp.check_output(['ffmpeg','-v','error','-i',str(track),'-ar',str(rate),'-ac','1','-f','f32le','-']),dtype='<f4')
 frames=np.lib.stride_tricks.sliding_window_view(np.pad(a,(384,384)),768)[::hop]
 # Independent transient detector with a shorter window and high-frequency content.
 mag=np.abs(np.fft.rfft(frames*np.hanning(768),axis=1)).astype('f4')
 lo=[2,6,15,38,95,199];hi=[6,15,38,95,199,360];fl=[]
 for l,r in zip(lo,hi):
  x=np.log1p(4*mag[:,l:r]);f=np.maximum(0,x[2:]-x[:-2]).mean(axis=1);f=np.pad(f,(2,0));fl.append(f/(nd.gaussian_filter1d(f,95)+.011))
 y=np.mean(fl,axis=0);peaks=sig.find_peaks(y,distance=17,prominence=.68)[0]*hop/rate*1000
 hits=[]
 for n in ns:
  t=n['time_ms']; hits += [t+v for v in (n.get('roll_offsets_ms') or n.get('volley_offsets_ms') or ([0,n['duration_ms']] if n['type']=='hold' else [0]))]
 hits=np.array(hits)
 gridpos=np.interp(hits,bars,np.arange(len(bars))*8); grid_error=np.abs(np.interp(gridpos.round(),np.arange(len(bars))*8,bars)-hits)
 def errors(ts):return abs(ts[:,None]-peaks[None,:]).min(axis=1)
 errs=errors(hits); neg=errors(hits+15000/d['bpm'])
 print(id,'hits',len(hits),'grid maximum ms',round(grid_error.max(),2),'near recorded attack within 55ms',round(100*(errs<=55).mean(),1),'quarter-beat control',round(100*(neg<=55).mean(),1),'median nearest onset',np.median(errs), 'silent notes',int((errs>150).sum()))

 for t,e in zip(hits,errs):
  if e>135:
   at=float(np.interp(t,bars,np.arange(len(bars))));b=int(at); ps=np.rint(np.interp(b+np.arange(8)/8,np.arange(len(bars)),bars));print(id,b,round((at-b)*8),round(e),np.round(errors(ps)).astype(int).tolist())