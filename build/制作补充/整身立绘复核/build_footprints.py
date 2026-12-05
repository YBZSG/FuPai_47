from pathlib import Path
import json

source=Path(__file__).parent/'鞋底与构图'
static,keys,dense=[json.loads((source/(k+'.json')).read_text(encoding='utf-8')) for k in ['static','keys','dense']]
def number(n):
    return format(round(n,4),'.4f').rstrip('0').rstrip('.') if n else '0'
def footprint(row):
    return (sum(row['feet_x'])*.5-.5)/(row['cell'][0]-2)
def numbers(xs,indent='\t\t\t'):
    return '[\n'+''.join(indent+', '.join(number(k) for k in xs[i:i+16])+',\n' for i in range(0,len(xs),16))+indent[:-1]+']'
def registration(name,rows):
    feet=[row['feet_x'] for row in rows]
    if name=='traveler_depart':
        return [(feet[96][1]-feet[i][1] if i>=96 else 0)/358 for i in range(113)]
    # The support switches from the rear shoe to the forward shoe on these painted frames.
    pivot,back,front={'boy_point':(64,0,1),'grandfather_wait':(16,1,0),'hermit_fan':(48,1,0),'boatman_guide':(48,1,0)}[name]
    forward_ground=feet[0][back]-feet[pivot][back]+feet[pivot][front]
    return [(feet[0][back]-feet[i][back] if i<=pivot else forward_ground-feet[i][front])/358 for i in range(113)]

text=['extends RefCounted\n', '# Measured in trimmed cell coordinates, from the two shoes and the opaque contact edge.\n', 'const STILL_FOOT_X := {\n']
for name,rows in static.items():text.append(f'\t"{name}": {number(footprint(rows[0]))},\n')
text+=['}\n\n','# Dense and original key drawings carry their own footprint and sole. A planted shoe stays on its stage mark until weight passes to the other foot.\n','const MOTION := {\n']
for name,rows in dense.items():
    text.append(f'\t"{name}": {{\n')
    for key,vals in [('foot_x',[footprint(r) for r in rows]),('sole_y',[r['sole'] for r in rows]),('key_foot_x',[footprint(r) for r in keys[name]]),('key_sole_y',[r['sole'] for r in keys[name]])]:
        text.append(f'\t\t"{key}": '+numbers(vals)+',\n')
    if name in ['boy_point','grandfather_wait','hermit_fan','boatman_guide','traveler_depart']:
        text.append('\t\t"planted_x": '+numbers(registration(name,rows))+',\n')
    text.append('\t},\n')
text.append('}\n')
dest=Path('F:/音游/FuPai_47/data/story/PortraitFootprints.gd');dest.write_text(''.join(text),encoding='utf-8')
