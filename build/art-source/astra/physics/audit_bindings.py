"""Neutral attachment/collision audit for the exported live physics cages."""
import json,sys
from pathlib import Path
import numpy as np
from bind_cloth import Glb,HERE,ROOT
base=Path(sys.argv[1]) if len(sys.argv)>1 else ROOT/'assets/world/creek_cloth'
out={}
for tag in ('traveler','fan_master'):
    g=Glb(base/('creek_'+tag+'_live.glb'));d=json.loads((base/(tag+'.json')).read_text())
    cs={c['name']:c for c in d['colliders']}
    tr=lambda n,v:(g.world(g.names[n])@np.r_[v,1])[:3]
    rows=[]
    for patch in d['patches']:
        p=np.array([tr(patch['anchor'],r) for r in patch['points']]);free=np.array(patch['inv_mass'])>0
        depth=0
        for n in patch['colliders']:
            c=cs[n];a=tr(c['a_joint'],c['a']);b=tr(c['b_joint'],c['b']);dr=b-a
            q=a+np.clip((p-a)@dr/(dr@dr),0,1)[:,None]*dr
            worst=float((c['radius']-np.linalg.norm(p-q,axis=1))[free].max())
            depth=max(depth,worst)
        rows.append({'name':patch['name'],'neutral_free_penetration_m':round(depth,6)})
    out[tag]=rows
print(out)
(HERE/'neutral-collision-check.json').write_text(json.dumps(out,indent=2))
