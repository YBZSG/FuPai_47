from pathlib import Path
import json,re,numpy as np
from collections import OrderedDict

root=Path('F:/音游/FuPai_47')
weights=json.loads((root/'data/story/acting_weight.json').read_text())['curves']
steps=np.arange(17)/16
filters=OrderedDict()
for row in (root/'data/story/StoryScript.gd').read_text(encoding='utf-8').splitlines():
    if 'pose_times' not in row: continue
    line=json.loads(row.strip().rstrip(','));action=line['portrait']+'_'+line['pose']
    if action not in filters:filters[action]=line['pose_times']
filters['traveler_ask']=[0,.28,.60,.89,1.4,1.76,1.99,2.34]

for mode in ['current','expanded','budget90','budget96','budget100']:
    print(mode)
    for action,beats in filters.items():
        natural=np.interp(steps,weights['ParamFootTransfer' if action in {'boy_point','traveler_depart'} else 'ParamGesture'],np.arange(61)/60)
        out=[0.]; used=[]
        slow=action in {'grandfather_wait','hermit_fan','traveler_grain','boatman_guide'}
        for prev,arrive in zip(beats,beats[1:]):
            length=min(arrive-prev,((1/3 if slow else .28) if mode=='current' else .56 if slow else .51))
            ratio=1.
            if mode.startswith('budget'):
                # Limit compression in a short piece of speech; a pair of drawings cannot both appear within one display tick.
                f=int(mode[6:])/100
                min_gap=min(1/60,length/16)*f
                ratio=max(0,min(1,(1/16-min_gap/length)/(1/16-min(np.diff(natural)))))
            times=steps*(1-ratio)+natural*ratio; used.append(round(ratio,2))
            out.extend(arrive-length+times[1:]*length)
        counts=[];miss=[]
        for phase in np.arange(32)/32:
            frames=np.arange(0,beats[-1]+.06,1/60)+phase/60
            indices=np.searchsorted(out,frames,side='right')-1;counts.append(len(set(indices)));miss.append(max(np.diff(indices))-1)
        print(action,f'{min(counts)}-{max(counts)} missed <= {max(miss)} curves={used}')
