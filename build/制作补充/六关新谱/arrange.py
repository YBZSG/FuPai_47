from pathlib import Path
import numpy as np,json,scipy.ndimage as nd
P=Path(__file__).parent
IDS=['valley','bridge','stockade','lantern','watergate','beacons']
BP=[112,126,144,160,132,150]
# Eight named route phrases, entered on downbeats identified from the mix.
SECTIONS=[[0,8,16,24,32,40,48,56],[0,8,17,26,35,47,56,64],[0,8,16,28,44,50,61,68],[0,8,24,36,52,62,78,94],[0,10,18,27,39,51,58,66],[0,7,14,26,39,48,64,74]]
LAST=[(59,2),(73,1),(79,0),(101,0),(69,1),(79,3)]
# Eighth-note slots, zero based. Each two-bar answer can be heard again later.
L=[((0,4),(0,4)),((0,2,4,6),(0,2,4,6)),((1,4),(0,4,6)),((0,2,3,6),(2,3,6)),((0,3,6),(0,3,6)),((0,4,7),(2,4,7))]
REPRISE=[[10],[12,30],[18,32,55],[16,28,42,65],[12,20,32,42,54],[8,18,29,38,52,65]]
# Per-song placements follow changes in instrumentation, energy, and action.
GUARDS=[[5,32,34,36,38,47,55],[10,14,25,33,43,51,60,67],[15,19,24,32,56,65,72],[20,30,54,68,82],[22,25,36,47,60,67],[12,24,33,44,57,71]]
HOLDS=[[6,16,18,20,22],[18,21,28,38,50,58,62],[10,13,29,37,43,46,62,74],[12,27,47,53,74,84,96],[15,29,37,45,52,62,68],[10,21,30,45,56,67,73]]
SLASH=[[],[40,48,53,65,70],[51,57,63,70,75],[25,29,37,40,46,58,63,69,79,86,90],[40,44,51,56,61,64],[27,34,41,49,54,59,63,69,75]]
CAM=[[],[],[51,57],[25,46,63,79],[],[]]
routes=json.load(open('data/story/routes.json',encoding='utf8'))
for k,id in enumerate(IDS):
 d=json.load(open(P/'original'/f'{id}.json',encoding='utf8')); z=np.load(P/f'{k+1}.npz'); bars=np.load(P/f'{k+1}bars.npy').astype(int);length=round(float(z['length'])*1000);bp=BP[k]
 def ms(bar,slot=0):return int(round(float(np.interp(bar+slot/8,range(len(bars)),bars))))
 lastbar,lastbeat=LAST[k];close=ms(lastbar,lastbeat*2)
 cuts=SECTIONS[k];real=[0]+[ms(b) for b in cuts[1:]]+[close,length]
 cue=[0,16000,32000,48000,64000,80000,96000,112000,117500,120000]
 def song(t):return int(round(float(np.interp(t,cue,real))))
 d['bpm']=bp;d['audio_path']='res://assets/audio/'+id+'.mp3'
 d['bar_starts_ms']=bars.tolist()
 for p in d['phrases']:p['start_ms'],p['end_ms']=song(p['start_ms']),song(p['end_ms'])
 if k==2:d['rhythm_lesson']['count']='第一小节等半拍再出手，下一小节回到正拍'
 if k==3:d['rhythm_lesson']['count']='第二拍连打两下，下一小节用同一对短音回应'
 if k==0:d['phrases'][-1]['hint']='听尾句的落音收刀，留出余响，和隐士一起作揖。'
 # Preserve spatial distances and timed camera shots of the painted stages.
 origspeed=d['speed_segments'];d['stage_cues_ms']=list(map(list,zip(cue,real)))
 if k==0:
  d['stage_cues_ms']+= [[48000+j*1000,ms(24+j//2,4*(j%2))] for j in range(1,16)]
  d['stage_cues_ms'].sort()
 d['speed_segments']=[dict(origspeed[min(j,7)],start_ms=a,move_speed=round(origspeed[min(j,7)]['move_speed']*(cue[j+1]-cue[j])/(real[j+1]-a),6)) for j,a in enumerate(real[:-1])]
 d['route']=[[song(t),kind,h] for t,kind,h in d.get('route',routes[min(k,4)])]
 d['notes']=[]; ns=d['notes']; direction=('right','up','left','down','right','left','up','down'); fx=z['on']; amps=z['amp'].sum(axis=0); env=z['env']; peak=nd.maximum_filter1d(env,9)
 def energy(b):return np.mean(amps[max(0,ms(b)//5):ms(b+1)//5]) /np.quantile(amps,.90)
 def add(typ,b,slot,enemy,**detail):
  n={'id':len(ns)+1,'type':typ,'time_ms':ms(b,slot),'enemy_type':enemy,**detail};ns.append(n);return n
 def line(b,slots,kind):
  for j,s in enumerate(slots):
   dr=direction[(b//2+2*j+b%2+k)%8]
   if len(ns)==0 and k==0:dr='right'
   add('note',b,s,kind,dir=dr)
 plain={}; protected=set()
 for idx,b in [(k,2)]+list(enumerate(REPRISE[k])):
  plain[b],plain[b+1]=L[idx];protected.update([b,b+1])
 # Answer motifs available at each level. Only rhythms already taught appear in early chapters.
 banks=[[(0,4),(0,), (4,), (2,6)],[(0,2,4,6),(0,4,6),(0,2,6),(0,4),(2,4,6)],[(1,4),(1,4,6),(0,3,4),(0,4),(0,2,4,6),(1,6)],[(0,2,3,6),(0,4,5),(2,3,6),(0,2,4,6),(0,3,4),(0,4)],[(0,3,6),(0,2,3,6),(0,3,4,6),(0,2,4,6),(1,4,6),(0,3,4,6)],[(0,3,6,7),(0,2,3,6),(0,4,7),(2,4,7),(0,2,4,6),(1,4,6),(0,3,6),(0,2,4,7)]]
 # Avoid a complex loop in quiet instrumental passages; keep a single answering attack.
 holes=[set(),{9,36,38,59}, {45,47,48,49}, {33,35,71,73,95,99}, {30}, {15}][k]
 for b in range(2,lastbar+1):
  ph=sum(x<=b for x in cuts)-1; enemy=('bamboo' if ph==0 else 'archer_body' if ph in (1,2) else 'hermit') if k==0 else ('elite' if ph>=5 else 'archer_body')
  if b==lastbar:line(b,[lastbeat*2],enemy);continue
  if b in protected:line(b,plain[b],enemy);continue
  if b in holes:continue
  if k==0 and ph==3:
   for s in (0,4):
    j=(b-24)*2+s//4;n=add('note',b,s,'stone',dir=('up','right','left','up')[j%4])
    if j in (5,9,13):n['opponent']='fan_master';n['dir']='right'
   continue
  if b in GUARDS[k]:
   # The player holds the whole volley; the projectiles fall on the recording's subdivisions.
   slots=[0,2,4] if k<2 else [0,1,3,4] if k in (3,5) else [0,2,3,5]
   if k==0 and b==5:slots=[0,1,2,4]
   if k==2 and b==24:slots=[0,2,4,6]
   if k==2 and b==65:slots=[0,2,3,4]
   if k==4 and b==67:slots=[0,3,4,6]
   add('parry',b,0,'leaf_fan' if k==0 and b>=32 else 'archer_volley',duration_ms=ms(b,slots[-1])-ms(b),volley_offsets_ms=[ms(b,j)-ms(b) for j in slots])
   if k==0 and b==5:line(b,[6],'archer_body')
   elif slots[-1]<6 and energy(b)>.48:line(b,[6],enemy)
   continue
  if b in HOLDS[k]:
   start=0;end=4 if k<2 or b%2 else 3
   if k==2 and b==10:end=4
   add('hold',b,start,'straw' if k==0 else 'pole',dir=('down' if k==0 and b==6 else direction[b%8]),end_note_dir=direction[(b+2)%8],duration_ms=ms(b,end)-ms(b,start))
   if k>0 and energy(b)>.43:line(b,[6],enemy)
   continue
  if (k==0 and ph in (5,6) and b%2==0) or b in SLASH[k]:
   slots=([[0,4],[0,2,6],[0,4,6],[0,2,4]][(b%8)//2] if k==0 else L[k][b%2]); st=ms(b,slots[0]); ofs=[ms(b,j)-st for j in slots]
   n=add('slash',b,slots[0],enemy,sub_hits=[{'offset_ms':o,'dir':direction[(b//2+2*j)%8]} for j,o in enumerate(ofs)],roll_offsets_ms=ofs,fever_max_taps=len(ofs),duration_ms=ofs[-1]+round(7500/bp))
   if k==0 and ph==5:n['keep_silver']=True
   if b in CAM[k]:n['duel_camera']=True
   continue
  if k==0 and ph in (1,2) and b%2==0 and ph==1:enemy='bamboo'
  strong=energy(b);bank=banks[k]
  if k==0 and ph==7:bank=[(0,4),(0,),(2,6)]
  elif strong<.25 or (k==3 and (32<=b<36 or 70<=b<78 or b>=94)):bank=[(0,),(4,),(0,4)]
  elif k==3 and (b%4==3 or b%8==1):bank=[(0,4),(2,6),(0,)]
  elif k==0:bank=bank+[L[0][0]]
  vals=np.array([peak[ms(b,s)//5] for s in range(8)])
  def score(pair):
   j,slots=pair
   # Rotate the preferred response at the end of each two-bar question.
   target=(b//2+2*(b%2)+ph)%len(bank)
   accent=np.mean(np.sqrt(vals[list(slots)]))
   return accent+(.47 if j==target else 0.)+.14*(len(slots)-2)*(strong-.38)
  slots=max(enumerate(bank),key=score)[1]
  if k==5 and b-1 in plain and plain[b-1][-1]==7:slots=tuple(s for s in slots if s!=0) or (2,)
  slots={(4,66):(0,3,6),(5,20):(0,3,6,7),(5,78):(0,3,4,7)}.get((k,b),slots)
  line(b,slots,enemy)
 assert all(a['time_ms']+a.get('duration_ms',0)<b['time_ms'] for a,b in zip(ns,ns[1:]))
 # Keep each event on one line, as with the existing charts.
 def lists(key,a):return '  "'+key+'": [\n'+',\n'.join('    '+json.dumps(v,ensure_ascii=False) for v in a)+'\n  ]'
 def field(key,v):return lists(key,v) if key in ('notes','phrases','speed_segments','route','stage_cues_ms') else '  '+json.dumps(key)+': '+json.dumps(v,ensure_ascii=False)
 order=['song_id','bpm','audio_path','audio_offset_ms','bar_starts_ms','rhythm_lesson','phrases','stage_cues_ms','speed_segments','route','notes']
 if k==0:order+=['performance_grid']
 Path(f'data/charts/{id}.json').write_text('{\n'+',\n'.join(field(key,d[key]) for key in order)+'\n}\n','utf-8')
 print(id,bp,'bars',len(bars)-1,'notes',len(ns),'inputs per minute',round(sum(len(n.get('sub_hits',[0]))+(n['type']=='hold') for n in ns)*60000/length,1),'last',close)
