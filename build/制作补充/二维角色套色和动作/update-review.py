from pathlib import Path
q=Path(__file__).parent
p=q/'painted-fight.gd';s=p.read_text(encoding='utf8')
start=s.index('\tvar found := false')
end=s.index('\tvar f=FileAccess.open(out_dir+"/fight.json"',start)
s=s[:start]+'''	await scan("turn",17870.,18238.,17,17840.,18200.)
	var crosses=[]
	for entry in events:
		if str(entry.tag).begins_with("turn"):crosses.append(entry)
	if crosses.size()<3 or crosses[0].mix!=0. or crosses[-1].mix!=1.:
		fail("Missing endpoint of the chapter 3 reveal")
	for entry in crosses:
		if entry.actor_id!=crosses[0].actor_id:fail("Cast changed during the turn")
	var baked=load("res://assets/art/campaign/stockade_guard_strokes.png").get_image()
	baked.save_png(out_dir+"/packed-sheet.png")
'''+s[end:]
s=s.replace('100550.,101620.','114550.,115180.').replace('id=124','id=139').replace('101283.,101483.,101500.','114750.,114983.,115000.')
s=s.replace('shots=[17667.,17983.,18000.,18100.]','shots=[17667.,17983.,18000.,18100.,18150.,18200.]')
s=s.replace('lerpf(reveal_a,reveal_b,.53)','lerpf(reveal_a,reveal_b,.41)').replace('lerpf(reveal_a,reveal_b,.85)','lerpf(reveal_a,reveal_b,.99)')
p.write_text(s,encoding='utf8')
