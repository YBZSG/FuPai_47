extends "res://landscape.gd"

func target_at(b: float, camera: float) -> Vector2:
	var m := Stage.distance(b)
	return Vector2(ANCHOR+m-camera,Stage.height_at(m)-89)

func world(rule: Rules, camera: float, phase: float) -> void:
	var b := rule.beat
	var part := Stage.section(b)
	mountains(camera,false,phase)
	for i in range(-1,12):
		var x := i*154-fposmod(camera*.23,154)
		var idx := floori(camera*.23/154)+i
		if posmod(idx,5) < 3:
			bamboo(x,477+sin(idx*8.9)*23,98+posmod(idx*21,90),-34+posmod(idx*19,53),Color("#718b77"),idx)
	var contour: Array = []
	var path: Array = []
	for i in range(-2,69):
		var x := i*20.0
		var route := Stage.height_at(camera+x-ANCHOR)
		var h := route + (48 if part==2 else 7)
		contour.append(Vector2(x,h+2.3*sin((camera+x)*.08)))
		path.append(Vector2(x,route))
	landform(contour,Color("#78978b") if part==2 else Color("#617e68"))
	if part==2:
		for i in 28:
			var x := fposmod(i*117.0-camera*.59,1420)-70
			var y := 525.0+posmod(i*43,112)
			ln(x,y,x+25+i%5*8,y,Color("#b0c5b2"),1.5)
	else:
		for i in 19:
			var x := fposmod(i*211.0-camera*.81,1570)-105
			var y := 501+posmod(i*69,136)
			poly([Vector2(x,y),Vector2(x+36,y-7),Vector2(x+18,y-1),Vector2(x-6,y+3)],Color("#77917a"))
	landform([Vector2(-10,644),Vector2(163,629),Vector2(302,654),Vector2(428,640),Vector2(610,669),Vector2(801,648),Vector2(980,620),Vector2(1140,627),Vector2(1290,594)],Color("#486454"))
	for i in 6:
		var x := fposmod(i*281.0-camera*1.16,1600)-130
		var y := 649+sin(i*7)*10
		for j in 4:
			poly([Vector2(x+j*8,y),Vector2(x+j*8-12+j*7,y-19-j%3*8),Vector2(x+j*8+2,y-2)],Color("#344f43"))
	line_points(path,Color("#dfe6c7"),2.5)
	grain()
	var player := target_at(b,camera)+Vector2(0,89)
	for e in rule.notes:
		var base := target_at(e.b,camera)+Vector2(0,89)
		if base.x < -110 or base.x>1380:
			continue
		var event_section := Stage.section(e.b)
		var recent: bool = e.last_grade != "" and e.last_grade != "失拍"
		match event_section:
			0:
				if not recent:
					bamboo(base.x,base.y+3,64,9,Color("#476047"),2)
				else:
					ln(base.x,base.y,base.x+2,base.y-12,INK,4)
			1:
				if e.kind=="hold":
					var push := 0.0
					if e.state=="holding" or recent:
						push = clampf(Stage.distance(b)-Stage.distance(e.b),0,e.len*101)
					var doll := Vector2(base.x+push+27,Stage.height_at(Stage.distance(e.b)+push))
					ln(doll.x,doll.y,doll.x+2,doll.y-49,Color("#685a3f"),4)
					ln(doll.x-17,doll.y-37,doll.x+17,doll.y-40,Color("#685a3f"),4)
					poly([doll+Vector2(-7,-44),doll+Vector2(8,-45),doll+Vector2(11,-22),doll+Vector2(-11,-22)],Color("#b29b60"))
					draw_circle(doll+Vector2(1,-51),7,Color("#ad955f"),true,-1,true)
			2:
				poly([base+Vector2(-31,2),base+Vector2(-15,-5),base+Vector2(19,-4),base+Vector2(31,2),base+Vector2(19,12),base+Vector2(-24,12)],Color("#516b60"))
				ln(base.x-25,base.y+1,base.x+23,base.y-1,Color("#c1cbb0"),3)
			3:
				if e.kind=="blade":
					for j in 5:
						var leaf := base+Vector2(j*33,-43-sin(j*.8)*14)
						if recent and leaf.x < player.x+18:
							continue
						poly([leaf,leaf+Vector2(7,-5),leaf+Vector2(18,-6),leaf+Vector2(9,0)],Color("#bca251"))
	if part>=4:
		var mentor_x := player.x+190+19*sin(b*.39)
		var mentor_y := Stage.height_at(camera+mentor_x-ANCHOR)
		actor(Vector2(mentor_x,mentor_y),1.13,b,"idle" if b>222.6 else "cut",true,-1)
	var pose := "run"
	var hit_age := 3.0
	var missed := false
	var hit_dir := 0
	for e in rule.notes:
		if e.state=="holding":
			pose="hold"
		var age: float=b-e.flash_beat
		if age>=0 and age<hit_age:
			hit_age=age
			missed=e.last_grade=="失拍"
			hit_dir=e.dir
			if age<.63 and not missed and pose!="hold":
				pose="cut"
	if missed and hit_age<.8 and part==2:
		player.y+=sin(hit_age/.8*PI)*35
		draw_arc(player+Vector2(0,3),14+hit_age*18,PI,TAU,20,CREAM,2,true)
	actor(player,1.10,b,pose)
	if hit_age<.55 and not missed:
		var strike := player+Vector2(12,-44)
		for j in 5:
			var d := Vector2.RIGHT.rotated(hit_dir*PI/2+(j-2)*.33)
			draw_line(strike+d*(12+hit_age*74),strike+d*(25+hit_age*84),Color(CREAM,1-hit_age/.55),2,true)
	var ring := target_at(b,camera)
	draw_circle(ring,29,Color("#476151",.39),true,-1,true)
	draw_arc(ring,29,0,TAU,48,CREAM,2.7,true)
	var pulse := 1-fposmod(b,1)
	draw_arc(ring,31+5*(1-pulse),0,TAU,48,Color(CREAM,pulse*.55),1.5,true)
	ln(ring.x,ring.y+35,ring.x,ring.y+41,CREAM,2)
	for e in rule.notes:
		draw_event(e,rule,camera)

func draw_event(e: Dictionary, rule: Rules, camera: float) -> void:
	var end_b: float=e.b+e.len
	if e.state=="done" or end_b<rule.beat-1:
		return
	var b: float=e.b
	var base := target_at(b,camera)
	var remaining := Stage.distance(b)-Stage.distance(rule.beat)
	var a := clampf((650-remaining)/330,0,1)
	if a<=0:
		return
	var fever: bool = e.mode=="fever" or (e.mode=="" and rule.in_fever() and b-Rules.GOOD<rule.fever_end)
	if e.kind=="hold":
		var trail: Array = []
		var from := maxf(b,rule.beat) if e.state=="holding" else b
		for k in 19:
			trail.append(target_at(lerpf(from,end_b,k/18.0),camera))
		if from < end_b:
			line_points(trail,Color(CREAM,a*.86),14)
			line_points(trail,Color(RED,a*(1.0 if e.state=="holding" else .52)),9)
		base=trail[0]
		draw_circle(trail[-1],7,Color(RED,a),true,-1,true)
	if e.kind=="slash":
		if fever:
			base=target_at(maxf(b,minf(end_b,rule.beat)),camera)
			glyph(base,"gold",0,24,a)
			for j in 3:
				draw_circle(base+Vector2((j-1)*10,33),3,INK if j<e.taps else CREAM,true,-1,true)
		else:
			for j in range(e.step,3):
				glyph(target_at(b+j,camera),"slash",Rules.SLASH_DIRS[j],21,a*(1.0 if j==e.step else .78))
	else:
		glyph(base,e.kind,e.dir,23,a,fever)

func energy_orb(rule: Rules, time: float) -> void:
	var p:=Vector2(1185,541)
	var active:=rule.in_fever()
	var ready:=rule.energy>=100
	var r:=42.0+(sin(time*6)*2 if ready else 0.0)
	draw_circle(p,r+3,Color(CREAM,.93),true,-1,true)
	draw_circle(p,r,Color("#2e443e",.87),true,-1,true)
	var fill := clampf((rule.fever_end-rule.beat)/8 if active else rule.energy/100,0,1)
	if fill>.001:
		var theta:=acos(clampf(1-2*fill,-1,1))
		var points: Array=[]
		for i in 40:
			var angle:=PI*.5+lerpf(-theta,theta,i/39.0)
			points.append(p+Vector2.from_angle(angle)*(r-2))
		poly(points,Color("#72a6ac") if not active else GOLD)
	draw_arc(p,r-4,0,TAU,56,Color(CREAM,.58),1,true)
	txt(p.x-r,p.y+12,"斩",36,CREAM,BRUSH,r*2,HORIZONTAL_ALIGNMENT_CENTER)
	txt(p.x-71,p.y+65,"狂斩中" if active else ("点按启用" if ready else "蓄势 %d%%"%roundi(rule.energy)),16,CREAM,BODY,142,HORIZONTAL_ALIGNMENT_CENTER)
