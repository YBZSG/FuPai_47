import sys,json,bpy
from pathlib import Path
out=Path(__file__).resolve().parent
sys.path.insert(0,str(Path.home()/'.codex/skills/blender-asset-qa/scripts'))
import qa_check,review_shots
for tag in ('traveler','fan_master'):
    bpy.ops.wm.open_mainfile(filepath=str(out/(tag+'.blend')))
    a=qa_check.run(profile='game',eps=.001)
    (out/(tag+'-qa.json')).write_text(json.dumps(a,indent=2),encoding='utf-8')
    for mode in ('random','wire'):
        review_shots.run(out=str(out/(tag+'-'+mode+'.png')),views=['back','right','three_quarter'],mode=mode,res=300)
