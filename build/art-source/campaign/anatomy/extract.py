"""Extract CC0 head and hands from the MPFB core base mesh and shape data."""
from pathlib import Path
from math import sqrt
import gzip,json
P=Path(__file__).resolve().parent
vertices=[];groups={};faces=[];current=''
for line in (P/'base.obj').read_text().splitlines():
    if line.startswith('v '): vertices.append([float(v) for v in line.split()[1:]])
    elif line.startswith('g '): current=line[2:];groups[current]=set()
    elif line.startswith('f '):
        face=[int(v.split('/')[0])-1 for v in line.split()[1:]]
        groups[current].update(face)
        if current=='body':faces.append(face)
for name,weight in [('asian-male-young',1.),('universal-male-young-maxmuscle-averageweight',.65)]:
    for line in gzip.decompress((P/(name+'.target.gz')).read_bytes()).decode().splitlines():
        if not line or line.startswith('#'):continue
        values=line.split();idx=int(values[0])
        for k in range(3):vertices[idx][k]+=float(values[k+1])*weight
def sub(a,b):return [x-y for x,y in zip(a,b)]
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def unit(a):
    length=sqrt(dot(a,a));return [x/length for x in a]
def center(name):return [sum(vertices[i][k] for i in groups[name])/len(groups[name]) for k in range(3)]
def part(test,convert):
    chosen=[f for f in faces if all(test(vertices[i]) for i in f)]
    ids=sorted({i for f in chosen for i in f});lookup={old:new for new,old in enumerate(ids)}
    return {'vertices':[convert(vertices[i]) for i in ids],'faces':[[lookup[i] for i in f] for f in chosen]}
neck=center('joint-neck')
head=part(lambda p:p[1]>neck[1]-.20,lambda p:[p[0]*.12,(p[2]-.03)*.12,(p[1]-neck[1])*.12])
wrist=center('joint-l-hand')
along=unit(sub(center('joint-l-finger-3-1'),wrist))
across=unit(sub(center('joint-l-finger-5-1'),center('joint-l-finger-2-1')))
normal=unit([across[1]*along[2]-across[2]*along[1],across[2]*along[0]-across[0]*along[2],across[0]*along[1]-across[1]*along[0]])
across=unit([along[1]*normal[2]-along[2]*normal[1],along[2]*normal[0]-along[0]*normal[2],along[0]*normal[1]-along[1]*normal[0]])
hand=part(lambda p:p[0]>3.65 and dot(sub(p,wrist),along)>-.17,
          lambda p:[dot(sub(p,wrist),across)*.105,dot(sub(p,wrist),normal)*.105,-dot(sub(p,wrist),along)*.105])
(P/'parts.json').write_text(json.dumps({'head':head,'hand':hand},separators=(',',':')),encoding='utf-8')
print({k:(len(v['vertices']),len(v['faces'])) for k,v in {'head':head,'hand':hand}.items()})
