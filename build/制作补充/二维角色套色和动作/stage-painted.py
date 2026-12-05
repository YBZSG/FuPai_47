from pathlib import Path
from shutil import copyfile
stage=Path("H:/FuPai-CastFix-20261205/project"); release=Path("H:/FuPai-Release-0.5.2/source")
copyfile(release/"scenes/gameplay/CampaignActor.gd",stage/"scenes/gameplay/CampaignActor.gd")
rel="scenes/gameplay/CampaignPassage.gd"
s=(release/rel).read_bytes().decode().replace("\r\n","\n")
for a,b in [
    ('if cast_mix<1.:\n\t\t\tvar on_paper','if cast_mix<1.:\n\t\t\tnote.fighter.paper_role="stockade_guard" if actor.stockade_guard else actor.form\n\t\t\tvar on_paper'),
    ('var palm: Array=ChapterFighter.HANDS.data[note.fighter.form][frame]\n\t\t\t\t\t\t\tnote.arrow_origins[i]=project_point(actor.position)+Vector2(palm[0],palm[1])*note.fighter.paper_scale','note.arrow_origins[i]=project_point(actor.position)+note.fighter.palm_at(frame)*note.fighter.paper_scale')]:
    assert s.count(a)==1
    s=s.replace(a,b)
(stage/rel).write_bytes(s.replace("\n","\r\n").encode())
for rel in ['assets/art/campaign/stockade_guard_motion.png','assets/art/campaign/stockade_guard_strokes.png','assets/art/campaign/stroke_hands.json','scenes/gameplay/ChapterFighter.gd','tools/bake_campaign_strokes.py']:
    copyfile(Path.cwd()/rel,stage/rel)
for rel in ['assets/art/campaign/stockade_guard_stroke_hands.json','tools/bake_stockade_guard.gd','tools/bake_stockade_guard.gd.uid']:
    (stage/rel).unlink(missing_ok=True)
print("Release staging uses the hand painted keys.")