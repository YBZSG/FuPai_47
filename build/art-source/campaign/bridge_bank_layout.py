"""One registry for distant houses and their bearing terraces on the bent river."""
from dataclasses import dataclass,asdict
from math import cos,sin
import bridge_path
WATER=-10.6
STATIONS=(3,7,18,22,27,35,43,52,57,65,72,78,86,91,99,105,114,119)
@dataclass(frozen=True)
class Site:
    key:str
    x:float
    y:float
    z:float
    width:float
    depth:float
    height:float
    shop:bool=False
    def outline(self,buffer=0.):
        w=self.width*.5+.43+buffer
        d=self.depth*.5+.48+buffer
        # Front porch, door setback and drip line are reserved as one plot.
        return [bridge_path.at(self.x,self.y)[:2],
                *[self.world(dx,dy) for dx,dy in ((-w,-d-(1.9 if self.shop else 0)),(w,-d-(1.9 if self.shop else 0)),(w,d),(-w,d))]]
    def world(self,dx,dy):
        x,y,a=bridge_path.at(self.x,self.y)
        return x+dx*cos(a)-dy*sin(a),y+dx*sin(a)+dy*cos(a)

def overlaps(a,b):
    for corners in (a,b):
        for i,p in enumerate(corners):
            q=corners[(i+1)%4];u=q[1]-p[1];v=p[0]-q[0]
            x=[u*a0+v*a1 for a0,a1 in a];y=[u*b0+v*b1 for b0,b1 in b]
            if max(x)<=min(y) or max(y)<=min(x):return False
    return True

def find_site(placed, key,x,y,z,w,d,h,shop=False):
    for dx,dy in [(0,0),(2.3,0),(-2.3,0),(0,3.8),(2.3,3.8),(-2.3,3.8),
                  (4.65,0),(-4.65,0),(0,7.6),(3.5,7.6),(-3.5,7.6),(0,11.)]:
        s=Site(key,x+dx,y+dy,z,w,d,h,shop)
        if any(overlaps(s.outline(.58)[1:],p.outline(.58)[1:]) for p in placed):continue
        placed.append(s)
        return s
    return None

def build_layout():
    sites=[]
    for i,t in enumerate(STATIONS):
        x=bridge_path.distance(t)
        y=29.+(i%3)*5.
        z=WATER+1.45+(i%3)*.39
        w=5.2+(i%3)*1.4
        find_site(sites,f'FarHome_{i:02d}_a',x,y,z,w,5.3,2.8+(i%4)*.35,i%5==2)
        if i%3==0:
            find_site(sites,f'FarHome_{i:02d}_b',x+7.25,y+1.7,z+.14,4.8,4.9,2.5)
            find_site(sites,f'FarHome_{i:02d}_c',x-1.1,y+8.25,z+.60,6.1,5.3,3.6)
        elif i%3==1:
            find_site(sites,f'FarHome_{i:02d}_b',x+w*.60+2.25,y+3.,z+.20,3.8,5.2,2.2)
        else:
            find_site(sites,f'FarHome_{i:02d}_b',x-3.1,y+8.3,z+.57,7.1,5.3,4.0)
    assert len({s.key for s in sites})==len(sites)
    return sites
SITES=build_layout()

# Low causeways link adjacent working yards rather than putting every cottage on
# an island. Never fill the wider breaks in the riverbanks merely to connect a graph.
def apron_edge(site,other):
    a,b=site.outline()[0],other.outline()[0]
    d=(b[0]-a[0],b[1]-a[1]);yaw=bridge_path.at(site.x)[2]
    u=d[0]*cos(yaw)+d[1]*sin(yaw);v=-d[0]*sin(yaw)+d[1]*cos(yaw)
    if site.shop and v<0 and abs(v)>abs(u)*.8:return None
    k=min((site.width*.5+.45)/max(abs(u),.0001),(site.depth*.5+.51)/max(abs(v),.0001))
    return site.world(u*k,v*k)

def link_layout():
    from itertools import combinations
    from math import hypot
    ranked=[]
    for a,b in combinations(SITES,2):
        p,q=apron_edge(a,b),apron_edge(b,a)
        if p is None or q is None:continue
        vx=q[0]-p[0];vy=q[1]-p[1];length=hypot(vx,vy)
        if not (1.18<length<=14.5) or abs(a.z-b.z)/length>.27:continue
        dx=-vy/length*.69;dy=vx/length*.69
        sleeve=[(p[0]-dx,p[1]-dy),(q[0]-dx,q[1]-dy),(q[0]+dx,q[1]+dy),(p[0]+dx,p[1]+dy)]
        if any(overlaps(sleeve,c.outline(.22)[1:]) for c in SITES if c not in (a,b)):continue
        ranked.append((round(length,6),a.key,b.key,a,b,p,q,sleeve))
    components={s.key:s.key for s in SITES};links=[];outs={s.key:0 for s in SITES}
    def find(x):
        while components[x]!=x:x=components[x]
        return x
    for _,ka,kb,a,b,p,q,sleeve in sorted(ranked):
        if find(ka)==find(kb) or max(outs[ka],outs[kb])>=3:continue
        if any(overlaps(sleeve,x[-1]) for x in links):continue
        components[find(kb)]=find(ka)
        outs[ka]+=1;outs[kb]+=1
        links.append((a,b,p,q,sleeve))
    return links
LINKS=link_layout()
