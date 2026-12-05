extends Control

const Stage = preload("res://stage.gd")
const Rules = preload("res://performance.gd")
const BODY: Font = preload("res://assets/sans.ttf")
const BRUSH: Font = preload("res://assets/brush.ttf")
const GRAIN: Texture2D = preload("res://assets/paper.png")
const PAPER := Color("#eee8d7")
const CREAM := Color("#f8f3e4")
const INK := Color("#243a34")
const MUTED := Color("#53675c")
const RED := Color("#ad402e")
const GOLD := Color("#e4af49")
const SAGE := Color("#819786")
const ANCHOR := 355.0

func txt(x: float, y: float, value: String, size_px: int, color := INK, font := BODY, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(font, Vector2(x,y), value, align, width, size_px, color)

func rect(x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(x,y,w,h), c)

func ln(x: float, y: float, xx: float, yy: float, c: Color, width := 1.0) -> void:
	draw_line(Vector2(x,y),Vector2(xx,yy),c,width,true)

func poly(points: Array, c: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points), c)

func shaped(origin: Vector2, coords: PackedVector2Array, scale_by: Vector2, c: Color) -> void:
	var out := PackedVector2Array()
	for p in coords:
		out.append(origin + p * scale_by)
	draw_colored_polygon(out,c)

func line_points(points: Array, c: Color, width: float) -> void:
	draw_polyline(PackedVector2Array(points),c,width,true)

func paper() -> void:
	rect(0,0,1280,720,PAPER)

func grain() -> void:
	draw_texture_rect(GRAIN,Rect2(0,0,1280,720),true,Color(1,1,1,.38))

func bamboo(x: float, y: float, height: float, lean: float, color: Color, seed_i: int) -> void:
	var foot := Vector2(x,y)
	var stem := Vector2(lean, -height)
	var thick := height * .009
	for n in 6:
		var a := foot + stem * (n / 6.0)
		var b := foot + stem * ((n+1) / 6.0)
		draw_line(a,b,color,maxf(1,thick*(1-.09*n)),true)
		draw_line(b-Vector2(thick*.65,0),b+Vector2(thick*.65,0),color,2,true)
		if n < 2:
			continue
		var side := -1.0 if (n+seed_i)%2 == 0 else 1.0
		var tip := b+Vector2(height*(.12+.016*((n+seed_i)%4))*side,-height*.105)
		draw_line(b,tip,color,maxf(1,thick*.35),true)
		for j in 4:
			var base := b.lerp(tip,.33+j*.21)
			var d := Vector2(side*(15+j*3), -15 if (j+n)%2==0 else 17)*height/220
			var across := d.orthogonal().normalized()*height*.010
			poly([base,base+d*.43+across,base+d,base+d*.52-across*.7],color)

func mountains(scroll: float, menu: bool, phase: float) -> void:
	paper()
	var sun := Vector2(946 if menu else 940, 203 if menu else 173)
	var rad := 64.0 if menu else 43.0
	draw_circle(sun,rad,Color("#c25b42"),true,-1,true)
	for layer in 3:
		var points: Array = [Vector2(-65,730)]
		var top: Array = []
		for i in range(-2,71):
			var x := i*20.0
			var t := x + scroll*(.035+layer*.050)
			var h := 321.0 + layer*67
			h += 39*sin(t*.0051+layer*1.4) + 29*sin(t*.013+layer*2.1)
			h += 13*sin(t*.029+layer*1.8)+6*sin(t*.063+layer*2)
			if menu:
				h += 98*clampf((690-x)/590,0,1) - 44*clampf((x-630)/470,0,1)
			top.append(Vector2(x,h))
		points.append_array(top)
		points.append(Vector2(1420,730))
		poly(points,[Color("#c2c9b8"),Color("#a6b7a6"),Color("#829b8c")][layer])
		# Small folded faces and broken ridge contours keep the terrain visibly polygonal.
		for i in range(4,top.size()-5,7):
			var p: Vector2 = top[i]
			var q: Vector2 = top[i+3]
			poly([p,top[i+1],top[i+2],q,p+Vector2(7,38+layer*8)], Color(0.23,.36,.30,.068))
		line_points(top,Color(.27,.37,.30,.12),1.1)
	for i in 9:
		var x := fposmod(i*183.0 - scroll*.13,1520)-110
		var y := 478.0+sin(i*2.8)*24
		ln(x,y,x+73+i%4*15,y-.9,Color(.94,.94,.83,.34),2)
	for i in 5:
		var x := 662+i*46+sin(phase*.19+i)*4
		var y := 164+sin(i*1.22)*21
		var s := 4.5+float(i%3)
		line_points([Vector2(x-s,y-2),Vector2(x,y+1),Vector2(x+s*.9,y-3)],Color("#61766b"),1.45)

func landform(points: Array, color: Color, bottom := 725.0) -> void:
	var pts := points.duplicate()
	pts.append(Vector2(points[-1].x,bottom))
	pts.append(Vector2(points[0].x,bottom))
	poly(pts,color)

func actor(p: Vector2, s: float, phase: float, action: String, mentor := false, facing := 1.0) -> void:
	var dark := Color("#263a34") if not mentor else Color("#405348")
	var coat := Color("#334d42") if not mentor else Color("#738776")
	var k := Vector2(s*facing,s)
	var swing := sin(phase*PI)*8
	var knelt := action == "fallen"
	var hold := action == "hold"
	var cut := action in ["cut","slash","gold"]
	var at := p + Vector2(0,absf(sin(phase*PI)) * -2*s) if action=="run" else p
	if knelt:
		at.y += 21*s
		k.y *= .62
	if action!="run":
		swing = -5 if hold else 0
	var scarf := RED if not mentor else Color("#cbbf9e")
	shaped(at,[Vector2(-2,-45),Vector2(-17,-45),Vector2(-31,-49+sin(phase)*2),Vector2(-44,-45),Vector2(-30,-46),Vector2(-14,-39)],k,scarf)
	shaped(at,[Vector2(-5,-19),Vector2(4,-17),Vector2(-10-swing,-8),Vector2(-15-swing,-2),Vector2(-24-swing,-2),Vector2(-16-swing,-10)],k,dark)
	shaped(at,[Vector2(0,-22),Vector2(10,-20),Vector2(13+swing,-11),Vector2(10+swing,-4),Vector2(17+swing,0),Vector2(5+swing,0),Vector2(4+swing,-9),Vector2(-5,-14)],k,dark)
	shaped(at,[Vector2(-3,-47),Vector2(6,-44),Vector2(6,-35),Vector2(11,-24),Vector2(16,-14),Vector2(0,-19),Vector2(-17,-16),Vector2(-9,-31)],k,coat)
	shaped(at,[Vector2(-2,-45),Vector2(1,-45),Vector2(2,-31),Vector2(9,-22),Vector2(5,-20),Vector2(-3,-32)],k,Color("#9dafa0"))
	shaped(at,[Vector2(-9,-29),Vector2(6,-32),Vector2(7,-28),Vector2(-9,-25)],k,scarf)
	draw_circle(at+Vector2(3,-52)*k,6.7*s,dark,true,-1,true)
	shaped(at,[Vector2(-11,-54),Vector2(1,-66),Vector2(5,-65),Vector2(19,-54),Vector2(8,-53),Vector2(-2,-52)],k,dark)
	shaped(at,[Vector2(-8,-54),Vector2(1,-63),Vector2(6,-59)],k,Color("#718577"))
	var hand := Vector2(23,-35) if hold else (Vector2(23,-45) if cut else Vector2(16,-31))
	line_points([at+Vector2(3,-42)*k,at+Vector2(12,-33)*k,at+hand*k],dark,4*s)
	var end := hand+ (Vector2(4,-32) if hold else (Vector2(35,-20) if cut else Vector2(34,-13)))
	shaped(at,[hand,hand+Vector2(4,2),end],k,Color("#eff1d9"))
	draw_line(at+hand*k,at+end*k,Color("#4e6355"),maxf(1,s),true)
	if cut:
		draw_arc(at+Vector2(13,-35)*k,38*s,-1.5 if facing>0 else 2.3,.25 if facing>0 else 4.0,18,Color("#f1e7b7"),2.6*s,true)

func seal(p: Vector2, s: float) -> void:
	rect(p.x,p.y,s,s,RED)
	draw_rect(Rect2(p+Vector2.ONE*s*.09,Vector2.ONE*s*.82),Color("#edc4a4"),false,1)
	for n in 2:
		var x := p.x+s*(.24+n*.30)
		ln(x+s*.12,p.y+s*.22,x-s*.02,p.y+s*.49,CREAM,s*.055)
		ln(x+s*.06,p.y+s*.36,x+s*.24,p.y+s*.36,CREAM,s*.05)
		ln(x+s*.13,p.y+s*.46,x+s*.08,p.y+s*.76,CREAM,s*.052)

func menu_art(time: float) -> void:
	mountains(0,true,time)
	landform([Vector2(364,633),Vector2(527,597),Vector2(591,547),Vector2(680,528),Vector2(723,494),Vector2(801,498),Vector2(878,453),Vector2(912,449),Vector2(930,444),Vector2(995,440),Vector2(1024,456),Vector2(1040,472),Vector2(1109,478),Vector2(1174,448),Vector2(1282,432)],Color("#4e6b5c"))
	for i in 9:
		bamboo(1045+i*33,487+sin(i)*13,114+i%4*32,-19+i%3*23,Color("#496555"),i)
	landform([Vector2(479,720),Vector2(605,664),Vector2(673,651),Vector2(755,601),Vector2(819,594),Vector2(873,557),Vector2(942,547),Vector2(1000,514),Vector2(1030,503),Vector2(1049,493),Vector2(1074,496),Vector2(1102,514),Vector2(1172,531),Vector2(1228,514),Vector2(1282,499)],Color("#304b40"))
	for i in 8:
		var x := 703+i*69
		var y := 637-i*13+sin(i)*8
		poly([Vector2(x,y),Vector2(x+31,y-13),Vector2(x+16,y-2),Vector2(x-12,y+10)],Color("#587361"))
	actor(Vector2(961,444),1.49,time*.28,"idle")
	for i in 4:
		bamboo(1198+i*30,558,225+i%3*62,-27+i*12,Color("#2d483d"),i)
	# A feathered paper margin gives the title clean negative space.
	draw_polygon(PackedVector2Array([Vector2(0,0),Vector2(530,0),Vector2(530,720),Vector2(0,720)]),PackedColorArray([PAPER,PAPER,PAPER,PAPER]))
	draw_polygon(PackedVector2Array([Vector2(530,0),Vector2(805,0),Vector2(805,720),Vector2(530,720)]),PackedColorArray([PAPER,Color(PAPER,0),Color(PAPER,0),PAPER]))
	for i in 6:
		var x := 875+i*46+sin(time*.46+i)*9
		var y := 237+fposmod(i*67+time*(4+i%3),263)
		poly([Vector2(x,y),Vector2(x+6,y-4),Vector2(x+12,y-5),Vector2(x+7,y)],Color("#758671"))
	grain()

func arrow(p: Vector2, d: int, radius: float, c: Color) -> void:
	var v: Vector2 = Stage.VECTORS[d]
	var across := v.orthogonal()
	var end := p+radius*v
	draw_line(p-radius*v,end,c,3.2,true)
	line_points([end-v*radius*.81+across*radius*.80,end,end-v*radius*.81-across*radius*.80],c,3.2)

func glyph(p: Vector2, kind: String, d: int, r: float, opacity := 1.0, automatic := false) -> void:
	var fg := Color(CREAM,opacity)
	var edge := Color(INK,opacity)
	if automatic:
		draw_circle(p,r+5,fg,true,-1,true)
	if kind == "slash":
		var v: Vector2 = Stage.VECTORS[d]
		var shape := [p+v*r*1.22,p-v*r*.64+v.orthogonal()*r*1.05,p-v*r*.64-v.orthogonal()*r*1.05]
		poly(shape,Color(Color("#c1ccc5"),opacity))
		line_points([shape[0],shape[1],shape[2],shape[0]],edge,2)
		arrow(p,d,r*.60,edge)
	elif kind == "blade":
		var outer := PackedVector2Array()
		for i in 21:
			var a := lerpf(-1.60,1.60,i/20.0)
			outer.append(p+Vector2(-cos(a)*r,sin(a)*r))
		for i in range(20,-1,-1):
			var a := lerpf(-1.60,1.60,i/20.0)
			outer.append(p+Vector2(-cos(a)*r*.18+2,sin(a)*r))
		draw_colored_polygon(outer,Color(GOLD,opacity))
		draw_polyline(outer,Color(Color("#7b622d"),opacity),1.5,true)
	elif kind == "gold":
		draw_circle(p,r,Color(GOLD,opacity),true,-1,true)
		draw_arc(p,r-3,0,TAU,42,edge,1.3,true)
		txt(p.x-r,p.y+r*.47,"斩",int(r*1.24),edge,BRUSH,r*2,HORIZONTAL_ALIGNMENT_CENTER)
	else:
		draw_circle(p,r,Color(RED,opacity),true,-1,true)
		draw_arc(p,r-3,0,TAU,40,Color(CREAM,.70*opacity),1.15,true)
		arrow(p,d,r*.54,fg)
