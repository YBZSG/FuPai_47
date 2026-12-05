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
 # A nine-second excerpt where the chapter lesson is audible with an added click for each action.
 example_bar=[10,30,55,65,54,65][i]; start=bars[example_bar]/1000.;end=min(start+9.0,len(a)/rate)
 mix=np.column_stack((a[int(start*rate):int(end*rate)]*.71,)*2)
 # Keep the tune in stereo in the final preview.
 raw=sp.check_output(['ffmpeg','-v','error','-i',str(track),'-ss',str(start),'-t',str(end-start),'-ar',str(rate),'-ac','2','-f','f32le','-']);mix=np.frombuffer(raw,'f4').reshape(-1,2).copy()*.74
 for hit in hits:
  j=round((hit/1000.-start)*rate)
  if j<0 or j>=len(mix):continue
  phase=float(np.interp(hit,bars,np.arange(len(bars))*8));tone=1570 if round(phase)%8==0 else 1150
  t=np.arange(min(round(.043*rate),len(mix)-j))/rate
  click=(np.sin(t*2*np.pi*tone)+.45*np.sin(t*2*np.pi*(tone*2.4)))*.21*np.exp(-t*120)*np.minimum(t/.001,1)
  mix[j:j+len(t)] += click[:,None]
 mix[:1440]*=np.linspace(0,1,1440)[:,None];mix[-4320:]*=np.linspace(1,0,4320)[:,None];clips.extend([mix,np.zeros((rate//3,2),'f4')])
arr=np.concatenate(clips); out=Path('build/previews/六关新谱-判定点试听.mp3')
sp.run(['ffmpeg','-y','-v','error','-f','f32le','-ar',str(rate),'-ac','2','-i','-','-codec:a','libmp3lame','-b:a','160k',str(out)],input=(arr*min(1,.94/np.max(abs(arr)))).astype('f4').tobytes(),check=True)
