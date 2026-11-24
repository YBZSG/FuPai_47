from pathlib import Path
source=Path("F:/音游/FuPai_47/build/art-source/竹溪造景.py").read_text("utf8")
exec(source[:source.index("# 连续河床")].replace("竹溪 · 三维原景","竹溪 · 斗笠侠客"))
hero=empty("Traveler");hips=empty("Pelvis",hero,(0,0,.83))
chest=empty("Torso",hips,(0,0,.08))
# 大色块先立剪影，暖灰交领、腰封与窄红巾只保留在运动中能辨认的线条。
b=Batch();rings(b,[(0,-.015,-.02,.22,.145),(0,0,.24,.28,.165),(0,.035,.47,.32,.145),(0,.035,.54,.15,.12)],"4c504c",12)
rings(b,[(0,-.012,-.035,.23,.15),(0,0,.073,.245,.158)],"302e2b",12)
b.part([(-.23,.12,.44),(-.12,.158,.49),(.17,.154,.06),(.10,.155,.07)],[(0,1,2,3)],"afa99a")
b.part([(-.19,-.125,.42),(-.10,-.146,.48),(.16,-.136,.09),(.095,-.151,.07)],[(0,1,2,3)],"85887e")
b.make("Tunic",chest)
b=Batch();rings(b,[(0,.025,.45,.064,.08),(0,.03,.64,.085,.09)],"241f20")
rings(b,[(0,.039,.55,.10,.108),(0,.055,.66,.13,.137),(0,.034,.79,.115,.10)],"222124")
b.make("InkFace",chest)
b=Batch()
rings(b,[(0,.028,.703,.412,.367),(-.01,.034,.734,.425,.373),(-.015,.019,.82,.258,.23),(-.022,.006,.975,.032,.030)],"302e2d",26)
rings(b,[(0,.028,.702,.412,.367),(-.01,.034,.714,.423,.37)],"9b885e",26)
# 两道编织的场景尺度笔触，贴合帽面。 
for i in [4,8,13,15,18]:
 a=2*pi*i/26+.12
 tube(b,(-.018+.09*cos(a),.012+.08*sin(a),.922),(-.01+.382*cos(a),.031+.33*sin(a),.744),.006,.009,"555044",4)
b.make("StrawHat",chest)
b=Batch();rings(b,[(0,.017,.468,.136,.137),(0,.021,.538,.12,.143),(0,.038,.566,.101,.125)],"9f382e",11)
b.make("ScarfKnot",chest)
for side in [-1,1]:
 suf="L" if side<0 else "R"
 hip=empty("Thigh"+suf,hips,(side*.122,0,0));knee=empty("Shin"+suf,hip,(0,0,-.43));ankle=empty("Ankle"+suf,knee,(0,0,-.40))
 b=Batch();rings(b,[(0,0,-.42,.095,.093),(0,0,-.28,.14,.127),(0,0,-.06,.161,.135),(0,0,.03,.123,.109)],"3b3c39",9);b.make("Trouser"+suf,hip)
 b=Batch();rings(b,[(0,-.015,-.39,.066,.067),(0,.005,-.23,.085,.085),(0,0,-.10,.100,.092),(0,0,0,.091,.094)],"373633",9)
 for t in [-.12,-.17,-.275]:rings(b,[(0,0,t-.016,.092 if t>-.20 else .082,.093 if t>-.2 else .078),(0,0,t,.093 if t>-.20 else .083,.095 if t>-.2 else .079)],"747367",9)
 b.make("Legwrap"+suf,knee)
 b=Batch();rings(b,[(0,.061,-.055,.083,.163),(0,.075,-.019,.088,.175),(0,.018,.054,.076,.095)],"242623",9);b.make("Shoe"+suf,ankle)
 shoulder=empty("Shoulder"+suf,chest,(side*.265,.017,.407));elbow=empty("Elbow"+suf,shoulder,(side*.055,0,-.265))
 b=Batch();rings(b,[(side*.055,0,-.30,.125,.13),(side*.018,0,-.17,.127,.137),(0,0,0,.119,.123)],"676b62" if side<0 else "52594f",9);b.make("Sleeve"+suf,shoulder)
 b=Batch();tube(b,(0,0,0),(0,.025,-.222),.080,.062,"34382f");tube(b,(0,.025,-.222),(0,.042,-.289),.062,.052,"322c28");b.make("Hand"+suf,elbow)
 if side>0:
    # 卷刃、护手和浅色锋脊形成侧光下的单一道亮线。
    b=Batch();tube(b,(0,-.085,-.25),(0,.137,-.25),.023,.019,"43382d")
    tube(b,(-.085,.12,-.25),(.085,.12,-.25),.024,.019,"ad9460",8)
    b.part([(-.029,.135,-.255),(.032,.135,-.24),(.050,.85,-.153),(.055,1.054,-.10),(.001,.859,-.188),(0,.131,-.237)],
      [(0,1,2,4),(4,2,3),(1,5,3,2)],["bac7bf","ddd8be","7d928d"])
    b.make("Dao",elbow)
 flap=empty("Coat"+suf,hips,(side*.085,-.019,.079))
 b=Batch();levels=[(side*.075,-.005,.0,.109,.124),(side*.092,-.035,-.21,.133,.139),(side*.115,-.085,-.426,.165,.128),(side*.141,-.154,-.567,.121,.102)]
 rings(b,levels,"51584f" if side<0 else "64695e",9)
 b.part([(side*.17,-.138,-.225),(side*.19,-.145,-.237),(side*.26,-.169,-.527),(side*.238,-.184,-.509)],[(0,1,2,3)],"a9a694");b.make("SplitRobe"+suf,flap)
 ribbon=empty("Ribbon"+suf,chest,(side*.072,-.086,.49))
 b=Batch();b.part([(0,0,.038),(0,0,-.028),(side*.07,-.195,.035),(side*.064,-.191,.093),(side*.155,-.38,.053),(side*.183,-.54,-.044),(side*.151,-.449,.086)],
 [(0,1,2,3),(3,2,4,6),(6,4,5)],"a43c30" if side<0 else "7b2c27");b.make("ScarfTail"+suf,ribbon)
bpy.ops.export_scene.gltf(filepath=str(out/"creek_traveler.glb"),use_active_scene=True,export_vertex_color="ACTIVE",export_active_vertex_color_when_no_material=True,export_materials="NONE",export_animations=False)
bpy.data.libraries.write(str(src/"踏溪侠客.blend"),{S},fake_user=True,compress=True)
print("actor",len(S.objects))

