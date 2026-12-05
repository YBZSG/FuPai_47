import pathlib,numpy as np,scipy.signal as s,scipy.ndimage as nd
P=pathlib.Path(__file__).parent
for i,bpms in enumerate([(112,74.66667),(126,84),(144,72),(160,80,106.6667),(132,88),(150,75,100)],1):
 d=np.load(P/f'{i}.npz'); env=nd.gaussian_filter1d(d['on'],1,axis=1); L=float(d['length']);print('song',i)
 for bpm in bpms:
  p=60/bpm; st=5;end=min(L-5,105)
  tt=np.arange(st,end,p)
  def sample(ts,x):return np.interp(ts*200,np.arange(len(x)),x)
  al=np.arange(0,p,.005); ss=np.array([sample((tt+t),env[0]).mean()*.55+sample((tt+t),d['env']).mean()*.45 for t in al]);offset=(st+al[np.argmax(ss)])%p
  print(' bpm',bpm,'phase',round(offset,3), 'strength',round(ss.max(),2))
  tt=np.arange(offset,end,p);bar=[]
  for ch in [env[0],d['env'],d['amp'][0]]:
   bar.append(np.array([sample(tt[k::8],ch).mean() for k in range(8)]).round(1))
  print('    mod 8',bar)
  if bpm==bpms[0]:
   print(' raw taps', np.round(s.find_peaks(d['env'][:round(p*200*16)],height=1.15,distance=12)[0]*.005,3))
   print(' chunks best vs grid (ms):',end=' ')
   for st in np.arange(0,L-3,6):
    ts=tt[(tt>=st)&(tt<st+6)];ts=np.arange(st+((offset-st)%p),min(st+6,L),p)
    shifts=np.arange(-p/2,p/2,.005)
    zs=np.array([np.mean(sample(ts+t,env[0])*.55+sample(ts+t,d['env'])*.45) for t in shifts]); print(round(shifts[zs.argmax()]*1000),end=' ')
   print()
