class_name CombatInk
extends Node2D

# 每一笔由一次实际命中写入，时间取自乐曲。墨痕留在碰撞地点。
var strokes: Array[Dictionary] = []
const RED := Color("#ae392b")
const SILVER := Color("#7296a2")
const GOLD := Color("#de9b37")
const IVORY := Color("#fff2ca")
const EDGE := Color("#302d2b")

func strike(origin: Vector2, contact: Vector2, kind: String, dir: String, index: int, final_hit: bool, accent: float) -> void:
	if strokes.size() >= 5: strokes.pop_front()
	var axis: Vector2 = {"left":Vector2(-0.93,-0.37),"right":Vector2(0.95,-0.32),"up":Vector2(0.31,-0.95),"down":Vector2(0.37,0.93)}.get(dir,Vector2.RIGHT)
	if kind == "frenzy": axis = Vector2.from_angle([0.58,-0.77,2.72,-1.30][posmod(index-1,4)])
	strokes.append({"born":Conductor.song_time_ms,"origin":origin,"contact":contact,"axis":axis,
		"kind":kind,"index":index,"final":final_hit,"accent":accent,"life":(335.0 if final_hit else (173.0 if kind=="frenzy" else 192.0))+68.0*accent})
	queue_redraw()

func _process(_delta: float) -> void:
	if strokes.is_empty() or Conductor.is_paused: return
	var now := Conductor.song_time_ms
	for i in range(strokes.size()-1,-1,-1):
		var age := now-float(strokes[i]["born"])
		if age < 0 or age >= float(strokes[i]["life"]) or not Conductor.is_playing: strokes.remove_at(i)
	queue_redraw()

func _draw() -> void:
	for mark in strokes:
		var t := clampf((Conductor.song_time_ms-float(mark["born"]))/float(mark["life"]),0,1)
		var fade := 1.0-smoothstep(0.38,1.0,t)
		var tip: Vector2 = mark["contact"]
		var axis: Vector2 = mark["axis"]
		var mode: String = mark["kind"]
		if mode=="bamboo":
			# A thin, short stroke crosses the actual cut. The crown carries the follow-through.
			var hand: Vector2 = mark["origin"]
			var end := tip+axis*24.
			var bend := axis.orthogonal()*(-16. if axis.y<.5 else 16.)
			_ribbon(hand,tip+bend,end,smoothstep(.12,1.,t)*.94,1.,8.*fade,Color(RED,.84*fade))
			_ribbon(hand,tip+bend*.7,end,smoothstep(.12,1.,t)*.94,1.,2.*fade,Color(IVORY,fade))
			if t<.5: draw_circle(tip,3.*(1.-2.*t),Color(IVORY,fade),true,-1,true)
			continue
		var heavy: bool = mark["final"]
		var color := GOLD if mode=="frenzy" else (SILVER if mode in ["slash","parry"] else RED)
		var accent := float(mark["accent"])
		var tip_reach := (175.0 if heavy else 108.0)*lerpf(.74,1.20,accent)
		var tail: Vector2 = mark["origin"]
		if mode == "frenzy" or mode == "slash":
			tail = tip-axis*(245 if heavy else 168)
		var bend := axis.orthogonal()*(52 if posmod(int(mark["index"]),2)==0 else -56)
		var finish := tip+axis*tip_reach
		var mid := tail.lerp(finish,0.46)+bend
		var front := lerpf(.65,1.,smoothstep(0,.19,t))
		var back := smoothstep(.26,1.,t)*.97
		if mode in ["slash","frenzy"]:
			var hand: Vector2 = mark["origin"]
			var sweep := hand.lerp(tip,0.59)+bend*1.26
			_ribbon(hand,sweep,tip,back,front,11*fade,Color(color,0.80*fade))
			_ribbon(hand+bend*.34,sweep+bend*.30,tip,back,front,4*fade,Color(IVORY,0.96*fade))
		var width := (34.0 if heavy else 20.0)*lerpf(.70,1.23,accent)*fade
		_ribbon(tail,mid,finish,back,front,width+9,Color(EDGE,fade*.74))
		_ribbon(tail,mid,finish,back,front,width,Color(color,fade))
		_ribbon(tail,mid-bend*.08,finish,back,front,width*.32,Color(IVORY,fade))
		var fine := bend*0.42
		_ribbon(tail+fine,mid+fine,finish-axis*20,back,front,5*fade,Color(color,fade*.83))
		if t < 0.11: continue
		var open := smoothstep(0.10,0.32,t)
		var rays := 6 if heavy else (4 if mode=="frenzy" else 2)
		for i in range(rays):
			var ray := axis.rotated((float(i)/maxf(1.,rays-1.)-.5)*1.9 if heavy else TAU*i/rays+.21)
			var length := (112.0 if heavy else 52.0)*(1.0 if i%2==0 else 0.60)
			var base := tip+ray*lerpf(1,23,t)
			var side := ray.orthogonal()*((7.0 if heavy else 4.0)*fade)
			var cusp := base+ray*(length*open+1)
			if heavy and mode=="frenzy":
				var shoulder := base+ray*(length*open*.35)
				draw_primitive(PackedVector2Array([base-side,shoulder-side*1.75,cusp+ray*5,shoulder+side*1.3]),PackedColorArray([Color("#9c6228",fade)]),PackedVector2Array())
				draw_primitive(PackedVector2Array([base,shoulder-side*1.5,cusp,shoulder+side*.8]),PackedColorArray([Color("#f3bd54",fade)]),PackedVector2Array())
			draw_primitive(PackedVector2Array([base-side,cusp,base+side]),PackedColorArray([Color(color,fade)]),PackedVector2Array())
			draw_line(base,cusp,Color(IVORY,fade),maxf(1.0,2.6*fade),true)
		if heavy:
			var radius := 24.0+66.0*open
			draw_arc(tip,radius,-1.2,3.38,36,Color(color,fade*.93),5*fade+1,true)
			draw_arc(tip,radius+6.0,2.65,4.36,16,Color(IVORY,fade),3.1*fade+1,true)
		draw_circle(tip, maxf(0.5,(14 if heavy else 8)*fade),Color(IVORY,fade),true,-1,true)

func _ribbon(a: Vector2, b: Vector2, c: Vector2, start: float, finish: float, width: float, color: Color) -> void:
	if width < 0.5 or start >= finish: return
	var strip := PackedVector2Array()
	var other := PackedVector2Array()
	for i in range(17):
		var u := lerpf(start,finish,i/16.0)
		var ab := a.lerp(b,u)
		var bc := b.lerp(c,u)
		var p := ab.lerp(bc,u)
		var normal := (bc-ab).normalized().orthogonal()
		var pressure := sin(PI*(0.008+0.984*i/16.0))*width*0.5
		strip.append(p-normal*pressure)
		other.append(p+normal*pressure)
	for i in range(16):
		draw_primitive(PackedVector2Array([strip[i],strip[i+1],other[i+1],other[i]]),PackedColorArray([color]),PackedVector2Array())
