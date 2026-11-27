"""Mountain switchbacks preserve the chart's musical travel distance."""
from pathlib import Path
from math import sin, cos
import json

PROJECT=Path(__file__).resolve().parents[3]
CHART=json.loads((PROJECT/'data/charts/stockade.json').read_text(encoding='utf-8-sig'))
STEP=.10
TURNS=[(4,14,.48),(18,30,-.35),(35,45,.58),(50,62,1.05),(67,77,.28),(83,94,-.48),(99,110,.38),(113,119,.72)]

def distance(seconds):
    total=0.
    segments=CHART['speed_segments']
    for i,segment in enumerate(segments):
        start=segment['start_ms']*.001
        end=segments[i+1]['start_ms']*.001 if i+1<len(segments) else seconds
        total+=max(0.,min(seconds,end)-start)*segment['move_speed']*.01
    return total

def heading(s):
    angle=0.
    for start,end,target in TURNS:
        a,b=distance(start),distance(end)
        if s<a:break
        u=max(0.,min(1.,(s-a)/(b-a)))
        angle+=(target-angle)*u*u*u*(u*(u*6-15)+10)
        if s<b:break
    return angle

x=y=0.
SAMPLES=[[0.,0.,0.]]
for i in range(1,int((distance(120)+85)/STEP)+2):
    angle=heading((i-.5)*STEP)
    x+=cos(angle)*STEP;y+=sin(angle)*STEP
    SAMPLES.append([round(x,6),round(y,6),heading(i*STEP)])

def at(s,offset=0.):
    slot=max(0.,min(len(SAMPLES)-1.001,s/STEP));i=int(slot);u=slot-i
    x,y,angle=[SAMPLES[i][k]*(1-u)+SAMPLES[i+1][k]*u for k in range(3)]
    if s<0:x+=s
    return x-sin(angle)*offset,y+cos(angle)*offset,angle

def save_route():
    (PROJECT/'assets/world/campaign/stockade_path.json').write_text(json.dumps({'step':STEP,'samples':SAMPLES},separators=(',',':')),encoding='utf-8')

if __name__=='__main__':save_route()
