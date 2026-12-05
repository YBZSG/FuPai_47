from pathlib import Path
import numpy as np, scipy.ndimage as nd, scipy.signal as sig
P=Path(__file__).parent
BP=[112,126,144,160,132,150]
# nominal downbeat phase; track 5 is anchored in the steady final third.
PH=[.283,1.136,.300,.053,.568545,.191]
for i,(bpm,phase) in enumerate(zip(BP,PH),1):
 d=np.load(P/f'{i}.npz'); s=d['length'];p=60/bpm; length=len(d['env']);on=d['on'];env=np.minimum(6,on[0])*.20+np.minimum(6,on[1])*.10+np.minimum(6,on[2])*.30+np.minimum(6,on[3])*.40
 env=nd.gaussian_filter1d(env,1.2); tt=np.arange(0,length)/200
 def samp(ts,feature):return np.interp(ts,tt,feature,left=0,right=0)
 n=int((s-phase)/p/4)+2
 # Smoothly track phase on 4-beat boundaries. Fit the subdivisions on either side,
 # also through quiet pickups and the deceleration in the final cadence.
 shifts=np.arange(-.67,.67,.005); anchors=phase+np.arange(n)*p*4
 obs=np.zeros((n,len(shifts)))
 for j,t in enumerate(anchors):
  ts=t+np.arange(-4,4.01,.5)*p
  obs[j]=np.mean(samp(shifts[:,None]+ts,env)*np.hanning(len(ts)+2)[1:-1],axis=1)
 costs=abs(shifts[:,None]-shifts[None,:])
 trans=(costs/.019)**2*.06+(costs/.06)**2*.1;loss=np.empty_like(obs);back=np.zeros_like(obs,dtype=int)
 pin=round((76-phase)/(4*p)) if i==5 else min(n-1,round((66-phase)/(4*p)))
 for j in range(n):
  scores=obs[j].copy()
  if j==pin:scores-=abs(shifts)/.012*.24
  if j==0:loss[0]=scores
  else:
   v=loss[j-1][:,None]-trans;back[j]=v.argmax(axis=0);loss[j]=np.max(v,axis=0)+scores
 idx=loss[-1].argmax();path=[]
 for j in list(range(n))[::-1]:
  path.append(shifts[idx]);idx=back[j,idx]
 offset=np.array(path[::-1]); bars=anchors+offset
 def wt(b):return np.interp(b,np.arange(n)*4,bars)
 # Instrument attack and rest measurements per bar.
 print('\n',i,'anchors (seconds + local offset ms)', list(zip(anchors[::4].round(1),np.round(offset[::4]*1000).astype(int))))
 phases=[]
 for k in range(8):
  ts=wt(np.arange(0,(n-2)*4,4)+k*.5)
  print(k,tuple(np.round([samp(ts,on[0]).mean(),samp(ts,env).mean(),samp(ts+.06,d['amp'][0]).mean()],1)),end='; ')
 print(); print('bar changes:')
 L=d['log']; index=np.arange(L.shape[-1])/40; feat=np.array([L[:,(index>=t)&(index<u)].mean(axis=1) if np.any((index>=t)&(index<u)) else np.zeros(len(L)) for t,u in zip(bars,bars[1:])]); feat=(feat-np.mean(feat,axis=0))/np.maximum(.25,feat.std(axis=0))
 novelty=np.zeros(len(feat))
 for j in range(2,len(feat)-2):novelty[j]=np.linalg.norm(feat[j:j+2].mean(axis=0)-feat[j-2:j].mean(axis=0))
 peaks=sig.find_peaks(novelty,distance=3)[0];print('boundary candidates:',[(v,round(bars[v],1),round(novelty[v],1)) for v in sorted(sorted(peaks,key=lambda k:-novelty[k])[:18])])
 amps=d['amp'].sum(axis=0)
 print('bars relative energy:', ' '.join(str(round(samp(wt(k*4+np.arange(4)),amps).mean()/np.quantile(amps,.96)*10)) for k in range(n-1)))
 print('last audible:',[(q,round(tt[np.flatnonzero(amps>np.quantile(amps,.95)*q)[-1]],2)) for q in [.05,.1,.2,.35]] )
 print('first 3 bar times',np.round(bars[:3],3),'last',np.round(bars[-4:],3))
 np.save(P/f'{i}bars.npy',np.round(bars*1000))

