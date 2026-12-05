from pathlib import Path
from shutil import copyfile
root=Path.cwd()
stage=Path("H:/FuPai-CastFix-20261205/project")
def update(rel, edits):
    p=stage/rel
    b=p.read_bytes()
    newline=b"\r\n" if b"\r\n" in b else b"\n"
    s=b.decode("utf8").replace("\r\n","\n")
    for before,after in edits:
        assert s.count(before)==1,(rel,before)
        s=s.replace(before,after)
    p.write_bytes(s.encode("utf8").replace(b"\n",newline))
update("scenes/gameplay/CampaignActor.gd",[('for side: float in [-1.,1.]:\n\t\tvar s := "L" if side<0. else "R"\n\t\tvar step := Vector3(side*.15,.04,side*.23)','var stance_depth := .35 if stockade_guard else .23\n\tfor side: float in [-1.,1.]:\n\t\tvar s := "L" if side<0. else "R"\n\t\tvar step := Vector3(side*.15,.04,side*stance_depth)')])
update("scenes/gameplay/CampaignPassage.gd",[('if cast_mix<1.:\n\t\t\tvar on_paper','if cast_mix<1.:\n\t\t\tnote.fighter.paper_role="stockade_guard" if actor.stockade_guard else actor.form\n\t\t\tvar on_paper'),('note.fighter.paper_scale=.89*on_paper.distance_to(project_point(actor.position+Vector3.UP))*METRE','var metres_per_pixel := float(ChapterFighter.GUARD_STROKE.data["view_height_m"])/ChapterFighter.CELL.y if actor.stockade_guard else .89*METRE\n\t\t\tnote.fighter.paper_scale=on_paper.distance_to(project_point(actor.position+Vector3.UP))*metres_per_pixel'),('var palm: Array=ChapterFighter.HANDS.data[note.fighter.form][frame]\n\t\t\t\t\t\t\tnote.arrow_origins[i]=project_point(actor.position)+Vector2(palm[0],palm[1])*note.fighter.paper_scale','note.arrow_origins[i]=project_point(actor.position)+note.fighter.palm_at(frame)*note.fighter.paper_scale')])
files=["scenes/gameplay/ChapterFighter.gd","assets/art/campaign/stockade_guard_strokes.png","assets/art/campaign/stockade_guard_stroke_hands.json","tools/bake_stockade_guard.gd","build/.gdignore"]
files+=["assets/audio/story/voice/"+line+".ogg" for line in ["ch3_lantern_intro_02","ch3_lantern_intro_04","ch4_watergate_intro_01","ch5_beacons_intro_03"]]
for rel in files:
    (stage/rel).parent.mkdir(parents=True,exist_ok=True)
    copyfile(root/rel,stage/rel)
print("updated",len(files)+2,"paths in",stage)
