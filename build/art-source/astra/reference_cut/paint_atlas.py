"""Create a single illustrated costume colour atlas from the approved costume study."""
from pathlib import Path
import json,numpy as np
from PIL import Image,ImageFilter
from scipy.ndimage import map_coordinates,gaussian_filter
OUT=Path(__file__).resolve().parent
S=2048;CELL=384;PAD=6
# Each strip has independently marked left and right garment boundaries at
# five levels. Off-axis boundaries follow the garment as the model's arm bends.
STRIPS={
'hero_chest':[(321,203,464,181),(326,224,462,220),(330,251,463,249),(333,279,463,277),(335,311,461,305)],
'hero_back':[(459,192,476,202),(446,218,469,229),(422,240,467,250),(401,267,460,277),(374,302,463,298)],
'hero_arm':[(473,194,496,197),(479,215,515,217),(477,248,528,242),(485,279,544,270),(477,298,552,303)],
'hero_elbow':[(483,277,540,279),(481,304,547,292),(477,316,550,307),(488,336,548,328),(493,350,540,344)],
'hero_collar':[(435,188,447,190),(408,215,424,218),(389,249,406,250),(366,279,385,281),(346,304,366,305)],
'hero_gore':[(341,440,372,441),(348,471,398,474),(356,507,425,516),(359,554,461,569),(363,613,516,644)],
'hero_gore_reverse':[(336,455,354,451),(326,483,351,475),(311,517,343,510),(290,561,338,542),(265,616,335,593)],
'hero_back_gore':[(425,514,456,525),(445,549,481,554),(467,591,523,596),(493,642,576,646),(526,699,627,714)],
'hero_pants':[(279,686,304,683),(279,713,310,702),(273,747,306,728),(252,771,305,758),(250,796,288,783)],
'hero_sash':[(341,323,437,316),(337,332,444,323),(331,342,443,334),(334,350,445,345),(335,357,445,352)],
'hero_scarf':[(349,167,440,145),(352,175,442,147),(357,184,441,156),(365,190,445,164),(367,194,442,168)],
'scholar_chest':[(1004,172,1044,147),(1008,187,1050,165),(1014,206,1054,184),(1024,224,1067,194),(1031,243,1061,215)],
'scholar_back':[(986,199,1005,189),(981,226,1015,213),(975,247,1024,226),(965,277,1019,250),(962,303,1012,274)],
'scholar_arm':[(1008,179,1024,175),(993,221,1024,211),(978,262,1028,254),(964,302,1042,290),(958,333,1040,317)],
'scholar_lower':[(1016,329,1114,313),(987,406,1095,390),(932,494,1074,460),(870,574,1044,529),(876,648,1016,598)],
'scholar_gore':[(1162,430,1184,430),(1158,530,1205,522),(1147,640,1223,638),(1133,785,1237,772),(1118,905,1250,914)],
'scholar_back_gore':[(1117,487,1130,484),(1092,575,1120,560),(1064,672,1112,652),(1031,784,1101,755),(984,913,1085,886)],
'scholar_collar':[(1054,135,1064,136),(1066,154,1076,150),(1077,164,1084,160),(1086,174,1090,170),(1091,179,1096,176)]}
charts=['hero_bodice','hero_sleeve','hero_extension','hero_lapel','hero_front','hero_reverse','hero_back','hero_leg','hero_belt','hero_silk','scholar_bodice','scholar_sleeve','scholar_cuff','scholar_front','scholar_reverse','scholar_back','scholar_lapel','scholar_belt']
source=np.asarray(Image.open(OUT.parent/'costume-study.png').convert('RGB').filter(ImageFilter.GaussianBlur(.40)),dtype=float)
H,W=source.shape[:2]
u,t=np.meshgrid(np.linspace(0,1,CELL-2*PAD),np.linspace(0,1,CELL-2*PAD));a=2*np.pi*u
def strip(name,x,y):
    knots=np.array(STRIPS[name]);row=np.linspace(0,1,len(knots))
    l,yl,r,yr=[np.interp(y,row,knots[:,i]) for i in range(4)]
    px=l+x*(r-l);py=yl+x*(yr-yl)
    return np.stack([map_coordinates(source[:,:,i],[py,px],order=1) for i in range(3)],axis=-1)
def sample(chart):
    front=(.5+.5*np.sin(a));horizontal=.5-.49*np.cos(a)
    if chart.endswith('bodice'):
        hero=chart.startswith('hero');pre='hero' if hero else 'scholar'
        # The printed light lapel is aligned with the sculpted one; the two
        # shirt halves map independently about the sloping crossover line.
        curve=.67-.40*t;refcurve=.76-.55*t
        x=np.where(horizontal<curve,horizontal/np.maximum(curve,.01)*refcurve,refcurve+(horizontal-curve)/(1-curve)*(1-refcurve))
        if hero:
            gap=.078
            x=np.where(horizontal<curve,x*(refcurve-gap)/refcurve,refcurve+gap+(x-refcurve)*(1-refcurve-gap)/(1-refcurve))
        outside=strip(pre+'_back',horizontal,t);inside=strip(pre+'_chest',x,t)
        weight=np.clip(np.sin(a)*3+.2,0,1)
        sampled=outside*(1-weight[:,:,None])+inside*weight[:,:,None]
        tone=(151,147,135) if hero else (174,172,149)
    elif chart in ('hero_sleeve','hero_extension','scholar_sleeve','scholar_cuff'):
        if chart=='hero_sleeve':sampled=strip('hero_arm',horizontal,t)
        elif chart=='hero_extension':sampled=strip('hero_elbow',horizontal,t)
        else:
            if chart=='scholar_cuff':sampled=strip('scholar_lower',u,.67+.30*t)
            else:
                upper=strip('scholar_arm',horizontal,np.minimum(1,t*1.65))
                lower=strip('scholar_lower',horizontal,np.clip((t-.30)/.70,0,1))
                w=np.clip((t-.42)/.19,0,1)[:,:,None];sampled=upper*(1-w)+lower*w
        tone=(156,150,134) if chart.startswith('hero') else (177,175,154)
    else:
        regions={'hero_lapel':'hero_collar','hero_front':'hero_gore','hero_reverse':'hero_gore_reverse','hero_back':'hero_back_gore','hero_leg':'hero_pants','hero_belt':'hero_sash','hero_silk':'hero_scarf','scholar_front':'scholar_gore','scholar_reverse':'scholar_back_gore','scholar_back':'scholar_back_gore','scholar_lapel':'scholar_collar','scholar_belt':'hero_sash'}
        x=horizontal if chart in ('hero_leg','hero_belt','scholar_belt') else u
        sampled=strip(regions[chart],x,t)
        tone={'hero_lapel':(174,164,145),'hero_front':(159,150,133),'hero_reverse':(145,135,119),'hero_back':(148,137,120),'hero_leg':(85,78,65),'hero_belt':(82,72,60),'hero_silk':(167,64,44),'scholar_front':(185,180,156),'scholar_reverse':(170,168,145),'scholar_back':(167,164,140),'scholar_lapel':(135,139,119),'scholar_belt':(82,79,65)}[chart]
    val=sampled@np.array([.299,.587,.114])
    # Divide by the paper-lit plane's value, retaining the actual drawn dark
    # shapes and broken ink edges. Paper grain is reduced at gameplay distance.
    bright=np.percentile(val,89)
    scale=np.clip(.10+1.01*(val/bright)**1.10,.23,1.16)
    if chart.endswith('lapel'):scale=np.clip(.47+.58*val/bright,.55,1.15)
    rgb=np.array(tone)[None,None,:]*scale[:,:,None]
    return np.uint8(np.clip(rgb,0,255))
def which(tag,name):
    pre='hero' if tag=='traveler' else 'scholar'
    if name=='Bias-cut bodice':return pre+'_bodice'
    if name.startswith('Folded lapel'):return pre+'_lapel'
    if name.startswith('Gathered upper sleeve'):return 'hero_sleeve'
    if name.startswith('Rolled sleeve extension'):return 'hero_extension'
    if name.startswith('Hanging rectangular sleeve'):return 'scholar_sleeve'
    if name.startswith('Sewn lower sleeve end'):return 'scholar_cuff'
    if name.startswith('Front riding gore'):return pre+('_front' if name.endswith('R') else '_reverse')
    if name.startswith('Back riding gore'):return pre+'_back'
    if name.startswith('Gathered breeches') and pre=='hero':return 'hero_leg'
    if name=='Deep wrapped sash':return pre+'_belt'
    if name.startswith(('ScarfFold','ScarfFly')) and pre=='hero':return 'hero_silk'
    return None

def local_uv(chart,n,uv,positions,physics_uv=None):
    y=(.95-uv[:,1])/.9
    if chart.endswith('bodice') or chart in ('hero_sleeve','hero_leg','hero_lapel','scholar_lapel'):y=1-y
    if chart.endswith('belt'):
        a=TAU*uv[:,0];y=1-(positions[:,1]+.041-.018*np.cos(a+.35))/.156
    if chart=='hero_silk':return np.column_stack((physics_uv[:,0],physics_uv[:,1]))
    return np.column_stack((uv[:,0],y)).clip(0,1)
TAU=2*np.pi
def rect(chart):
    i=charts.index(chart);x=(i%5)*CELL+PAD;y=(i//5)*CELL+PAD
    return np.array([x+.5,y+.5])/S,(CELL-2*PAD-1)/S
if __name__=='__main__':
    atlas=Image.new('RGB',(S,S),(128,121,102));index={}
    for i,chart in enumerate(charts):
        tile=np.pad(sample(chart),((PAD,PAD),(PAD,PAD),(0,0)),mode='edge')
        atlas.paste(Image.fromarray(tile),((i%5)*CELL,(i//5)*CELL))
        tl,span=rect(chart);index[chart]={'origin':tl.tolist(),'span':float(span)}
    atlas.save(OUT/'costume-paint.png',optimize=True)
    (OUT/'paint-charts.json').write_text(json.dumps(index,indent=2))
