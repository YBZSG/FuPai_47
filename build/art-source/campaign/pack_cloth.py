"""Convert simulated, joint-local cloth into contiguous GPU frame rows."""
from pathlib import Path
import json, sys
import numpy as np

HERE=Path(__file__).resolve().parent
form=sys.argv[1] if len(sys.argv)>1 else 'traveler'
knife=form=='knife'
bridge=form in ('thrower','pole')
enemy=knife or bridge
SOURCE=HERE/('cloth_'+form if enemy else 'cloth')
OUT=HERE/('cloth_'+form+'_pack' if enemy else 'cloth_pack')
OUT.mkdir(exist_ok=True)
labels=['guard','right','left','up','down','air_right','air_left','air_up','air_down','recoil','air_recoil','push','retreat'] if knife else ['run','walk','advance','right','left','up','down','guard','push']
if bridge: labels=['guard','motion','recoil'] if form=='thrower' else ['guard','motion','push','recoil','retreat']
if bridge: labels+=['air_guard','air_motion','air_recoil'] if form=='thrower' else ['air_guard','air_motion','air_push','air_recoil']
meta=[json.loads((SOURCE/f'{clip}.json').read_text()) for clip in labels]
manifest={'clips':{},'pieces':[]}
for name,piece in meta[0]['pieces'].items():
    table=[];base=0
    for clip,document in zip(labels,meta):
        p=document['pieces'][name]
        frames=p['frames'];count=p['vertices']
        data=np.fromfile(SOURCE/f'{clip}_{name}.bin',np.float32).reshape(frames,count,6)
        pose_start=document['frame_start']
        looping=clip in ('run','walk','advance','guard','push','retreat','air_guard','air_push')
        if enemy and not looping:
            data=data[96:216];frames=120;pose_start=96
        if clip=='retreat': data=data[-30:];frames=30;pose_start=210
        if looping:
            if enemy and clip!='retreat': data=data[-120:];frames=120;pose_start=120
            # Remove the small last-cycle drift over eight frames at each end.
            seam=(data[0]+data[-1])*.5
            original_first=data[0].copy();original_last=data[-1].copy()
            for i in range(8):
                weight=(1-i/8)**2
                data[i]+=weight*(seam-original_first)
                data[-1-i]+=weight*(seam-original_last)
        if enemy:
            data=data[::2];frames=len(data)
        rows=np.ones((frames,2,count,4),dtype=np.float32)
        rows[:,0,:,:3]=data[:,:,:3];rows[:,1,:,:3]=data[:,:,3:]
        table.append(rows.reshape(frames*2,count,4))
        manifest['clips'][clip]={'start':base,'count':frames,'pose_start':pose_start,'fps':30 if enemy else 60}
        base+=frames
    table=np.concatenate(table)
    key=name.split('__')[1]
    table.astype(np.float16).tofile(OUT/f'{key}.bin')
    geometry={**piece,'first':table[0,:,:3].tolist(),'normal':table[1,:,:3].tolist()}
    (OUT/f'{key}.json').write_text(json.dumps(geometry,separators=(',',':')),encoding='utf-8')
    manifest['pieces'].append({'name':key,'parent':piece['parent'],'width':table.shape[1],'height':table.shape[0]})
(OUT/'manifest.json').write_text(json.dumps(manifest,separators=(',',':')),encoding='utf-8')
print('PACKED_CLOTH',len(manifest['pieces']),manifest['clips'])
