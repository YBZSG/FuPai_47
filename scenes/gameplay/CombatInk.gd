class_name CombatInk
extends Node2D

# 每一笔由一次实际命中写入，时间取自乐曲。墨痕留在碰撞地点。
var strokes: Array[Dictionary] = []
const RED := Color("#ae392b")
const SILVER := Color("#7296a2")
const GOLD := Color("#de9b37")
const IVORY := Color("#fff2ca")
const EDGE := Color("#302d2b")
const BRUSH := preload("res://assets/art/campaign/combat_brush_v1.png")
const RIPPLE_SHADER := preload("res://scenes/gameplay/InkRipple.gdshader")
var _ripple_layer: Node2D

func _ready() -> void:
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://scenes/gameplay/CombatBrush.gdshader")
	material = ink
	_ripple_layer = Node2D.new()
	_ripple_layer.z_index = -1
	var rmat := ShaderMaterial.new()
	rmat.shader = RIPPLE_SHADER
	_ripple_layer.material = rmat
	_ripple_layer.draw.connect(_draw_ripples)
	add_child(_ripple_layer)

func strike(origin: Vector2, contact: Vector2, kind: String, dir: String, index: int, final_hit: bool, accent: float) -> void:
	if strokes.size() >= 5: strokes.pop_front()
	var axis: Vector2 = {"left":Vector2(-0.93,-0.37),"right":Vector2(0.95,-0.32),"up":Vector2(0.31,-0.95),"down":Vector2(0.37,0.93)}.get(dir,Vector2.RIGHT)
	if kind == "frenzy": axis = Vector2.from_angle([0.58,-0.77,2.72,-1.30][posmod(index-1,4)])
	var finishing := final_hit and kind in ["slash","frenzy","hold"]
	strokes.append({"born":Conductor.song_time_ms,"origin":origin,"contact":contact,"axis":axis,
		"kind":kind,"index":index,"final":finishing,"accent":accent,"life":(255.0 if finishing else (132.0 if kind=="frenzy" else 152.0))+38.0*accent})
	queue_redraw()
	if _ripple_layer != null: _ripple_layer.queue_redraw()

func _process(_delta: float) -> void:
	if strokes.is_empty() or Conductor.is_paused: return
	var now := Conductor.song_time_ms
	for i in range(strokes.size()-1,-1,-1):
		var age := now-float(strokes[i]["born"])
		if age < 0 or age >= float(strokes[i]["life"]) or not Conductor.is_playing: strokes.remove_at(i)
	queue_redraw()
	if _ripple_layer != null: _ripple_layer.queue_redraw()

func _draw_ripples() -> void:
	for mark in strokes:
		var t: float = clampf((Conductor.song_time_ms - float(mark["born"])) / float(mark["life"]), 0.002, 0.998)
		var tip: Vector2 = mark["contact"]
		var mode: String = mark["kind"]
		var heavy: bool = mark["final"]
		var accent: float = float(mark["accent"])
		var radius: float = (52.0 if mode == "bamboo" else (138.0 if heavy else 86.0)) * lerpf(0.84, 1.18, accent)
		var tint: Color = GOLD if mode == "frenzy" else (SILVER if mode in ["slash", "parry"] else (EDGE if mode == "bamboo" else RED))
		var packed := Color(tint.r, tint.g, tint.b, t)
		var pts := PackedVector2Array([
			tip + Vector2(-radius, -radius),
			tip + Vector2(radius, -radius),
			tip + Vector2(radius, radius),
			tip + Vector2(-radius, radius),
		])
		var uvs := PackedVector2Array([Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)])
		_ripple_layer.draw_primitive(pts, PackedColorArray([packed, packed, packed, packed]), uvs)

func _draw() -> void:
	for mark in strokes:
		var t := clampf((Conductor.song_time_ms-float(mark["born"]))/float(mark["life"]),0,1)
		var fade := 1.0-smoothstep(0.28,1.0,t)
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
		var front := lerpf(.84,1.,smoothstep(0,.11,t))
		var back := smoothstep(.17,1.,t)*.97
		if mode in ["slash","frenzy"]:
			var hand: Vector2 = mark["origin"]
			var sweep := hand.lerp(tip,0.59)+bend*1.26
			_ribbon(hand,sweep,tip,back,front,11*fade,Color(color,0.80*fade))
			_ribbon(hand+bend*.34,sweep+bend*.30,tip,back,front,4*fade,Color(IVORY,0.96*fade))
		var width := (46.0 if heavy else 28.0)*lerpf(.70,1.23,accent)*fade
		_ribbon(tail,mid,finish,back,front,width+5,Color(EDGE,fade*.66))
		_ribbon(tail,mid,finish,back,front,width,Color(color,fade))
		_ribbon(tail,mid-bend*.08,finish,back,front,width*.18,Color(IVORY,fade*.90))
		var fine := bend*0.42
		_ribbon(tail+fine,mid+fine,finish-axis*20,back,front,5*fade,Color(color,fade*.83))
		var flash := 1.-smoothstep(.056,.255,t)
		if flash>0.:
			var reach := (35. if heavy else 21.)*flash
			draw_primitive(PackedVector2Array([tip-axis*reach*1.3,tip-axis.orthogonal()*reach*.30,
				tip+axis*reach,tip+axis.orthogonal()*reach*.30]),PackedColorArray([Color(IVORY,flash)]),PackedVector2Array())
		var open := smoothstep(.0,.19,t)
		var rays := 4 if heavy else 2
		for i in range(rays):
			var ray := axis.rotated((float(i)/maxf(1.,rays-1.)-.5)*1.9 if heavy else TAU*i/rays+.21)
			var length := (128.0 if heavy else 66.0)*(1.0 if i%2==0 else 0.60)
			var base := tip+ray*lerpf(1,23,t)
			var cusp := base+ray*(length*open+1)
			var shoulder := base.lerp(cusp,.42)+ray.orthogonal()*(10. if i%2==0 else -8.)
			_ribbon(base,shoulder,cusp,0.,1.,(15. if heavy else 7.)*fade,Color(color,fade*.92))
			_ribbon(base,shoulder,cusp,0.,.84,(4. if heavy else 2.)*fade,Color(IVORY,fade*.82))
		if heavy:
			var side := axis.orthogonal()*(34.+52.*open)
			_ribbon(tip-side-axis*28.,tip+axis*65.,tip+side,back,front,14.*fade,Color(color,fade*.74))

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
		var pressure := width*.5
		strip.append(p-normal*pressure)
		other.append(p+normal*pressure)
	for i in range(16):
		var u := .04+.94*lerpf(start,finish,i/16.)
		var v := .04+.94*lerpf(start,finish,(i+1)/16.)
		draw_primitive(PackedVector2Array([strip[i],strip[i+1],other[i+1],other[i]]),PackedColorArray([color]),
			PackedVector2Array([Vector2(u,.20),Vector2(v,.20),Vector2(v,.90),Vector2(u,.90)]),BRUSH)
