from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
from scipy import ndimage
import numpy as np,sys
originals=[Path(r"C:/Users/21293/.codex/generated_images/01a235c1-1dd0-7941-9312-5de9736b28ee/exec-83772de2-3b6e-4290-bade-e95d918bc232.png"),Path(r"C:/Users/21293/.codex/generated_images/01a235c1-1dd0-7941-9312-5de9736b28ee/exec-3c919209-bf29-41e9-b9f5-d72036453296.png")]
marks=[
 [(204,105,257,235,135,284,14,315),(639,104,699,235,585,266,491,189),(1079,103,1134,235,1025,212,934,97),(1536,114,1575,240,1496,54,1671,27),(191,554,248,687,179,487,360,498),(621,561,679,687,541,715,433,779),(1050,569,1116,690,997,751,883,788),(1513,558,1573,689,1451,740,1328,770)],
 [(296,169,357,350,265,87,509,45),(900,172,990,353,810,279,692,113),(262,748,391,910,218,920,13,952),(851,765,986,915,793,1029,627,1098)]]
cell=(440,370); sheet=Image.new("RGBA",(4*cell[0],3*cell[1])); allmarks=[];crosses=[]
for n,path in enumerate(originals):
    a=np.array(Image.open(path).convert('RGBA'))
    labels,count=ndimage.label(a[:,:,3]>60)
    boxes=ndimage.find_objects(labels)
    comps=[(idx+1,(sl[1].start,sl[0].start,sl[1].stop,sl[0].stop)) for idx,sl in enumerate(boxes) if (sl[1].stop-sl[1].start)*(sl[0].stop-sl[0].start)>6000]
    comps.sort(key=lambda item:(round(item[1][3]/(a.shape[0]/2)),item[1][0]))
    scale=[.80,.59][n]
    for j,(label,box) in enumerate(comps):
        index=len(allmarks);x0,y0,x1,y1=box
        x0=max(x0-4,0);y0=max(y0-4,0);x1=min(x1+4,a.shape[1]);y1=min(y1+4,a.shape[0])
        data=a[y0:y1,x0:x1].copy()
        data[:,:,3]*=ndimage.binary_dilation(labels[y0:y1,x0:x1]==label,iterations=3)
        tile=Image.fromarray(data).resize((round((x1-x0)*scale),round((y1-y0)*scale)),Image.Resampling.LANCZOS)
        ox=index%4*cell[0]+(cell[0]-tile.width)//2
        oy=(index//4+1)*cell[1]-13-tile.height
        sheet.paste(tile,(ox,oy))
        source=np.array(marks[n][j]).reshape(-1,2)
        points=np.array([ox,oy])+(source-[x0,y0])*[tile.width/(x1-x0),tile.height/(y1-y0)]
        allmarks.append((points*[645/sheet.width,484/sheet.height]).round(2).flatten().tolist())
        crosses.append(points)
sheet.save('assets/art/campaign/stockade_guard_motion.png')
qa=Image.new('RGB',sheet.size,'#eae3d2');qa.paste(sheet,mask=sheet.getchannel('A'));d=ImageDraw.Draw(qa)
for j,points in enumerate(crosses):
    for i,(x,y) in enumerate(points):
        d.ellipse((x-4,y-4,x+4,y+4),outline=['red','blue','cyan','orange'][i],width=2)
    d.text((cell[0]*(j%4)+8,cell[1]*(j//4)+8),str(j),fill='black')
qa.thumbnail((1100,700));qa.save(Path(__file__).parent/'painted-anchors.jpg',quality=94)
print("source",sheet.size)
for i,p in enumerate(allmarks):print(str(i)+": ("+', '.join(map(str,p))+"),")
