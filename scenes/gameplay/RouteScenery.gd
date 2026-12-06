extends Node2D
## 手绘沿途布景。所有横向位移都由路线与镜头位置决定，乐句跳转也回到同一地点。

enum Motif { PINE, TEAHOUSE, LOOKOUT, MOONGATE, SKIFF, WINCH,
	PAVILION, MILL, GRANARY, LANTERN_SHOP, WAREHOUSE, BEACON_TOWER,
	BAMBOO, TEA_STALL, TIMBER, PLUM_RAIL, FISHING_BOAT, BRAZIER }
const SHEETS := [preload("res://assets/art/campaign/wayside_landmarks.png"),
	preload("res://assets/art/campaign/wayside_buildings.png"),
	preload("res://assets/art/campaign/wayside_foreground.png")]
const BANKS := preload("res://assets/art/campaign/near_banks.png")
const BANK_CUTS := [Rect2(505,21,1190,192),Rect2(520,350,1180,145),
	Rect2(29,576,1680,199),Rect2(24,875,1670,169)]
const MID_RATE := .65
const NEAR_RATE := 1.20
const BANK_RATE := 1.48
const MID_INKS := [Color("#e2e4cbe8"),Color("#e7dfc6ee"),Color("#e0d1b8ee"),
	Color("#8495b4f2"),Color("#e3d9bded"),Color("#8294adf4")]
const NEAR_INKS := [Color.WHITE,Color("#acae9b"),Color("#b4a186"),
	Color("#93a0b1"),Color("#a8a699"),Color("#788ba3")]
const AIR := [Color("#ccbfa0"),Color("#d4c8ab"),Color("#c6b398"),Color("#8494ae"),
	Color("#ccc7a9"),Color("#7c8ca2")]
const M := Motif
const ALONG_ROAD := [
	[], [M.TEAHOUSE,M.MILL,M.PINE,M.TEA_STALL,M.PAVILION],
	[M.LOOKOUT,M.TIMBER,M.GRANARY,M.PINE], [M.MOONGATE,M.LANTERN_SHOP,M.PLUM_RAIL],
	[M.WAREHOUSE,M.WINCH,M.TEA_STALL], [M.WINCH,M.BEACON_TOWER,M.WAREHOUSE]]
const NEAR_ROAD := [
	[], [M.BAMBOO,M.TEA_STALL,M.PLUM_RAIL], [M.TIMBER,M.BAMBOO,M.TIMBER],
	[M.PLUM_RAIL,M.BAMBOO], [M.WINCH,M.TEA_STALL,M.BAMBOO], [M.BRAZIER,M.TIMBER,M.WINCH]]
const ON_WATER := [M.SKIFF,M.FISHING_BOAT]

var chapter: int
var terrain: RouteTerrain
var middle: Array[Dictionary] = []
var near: Array[Dictionary] = []
var banks: Array[PackedVector3Array] = []

func populate(route: RouteTerrain, style: int) -> void:
	chapter = style
	terrain = route
	show_behind_parent = true
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://scenes/gameplay/WaysideInk.gdshader")
	ink.set_shader_parameter("air",AIR[chapter])
	ink.set_shader_parameter("wash",.33 if chapter in [0,1,2,4] else .27)
	material = ink
	var rng := RandomNumberGenerator.new()
	rng.seed = 97133 + 107 * style
	for band in 2:
		var x: float = [1720.,1660.,1500.,1980.,1560.,1820.][chapter] if band == 0 else 145.
		var section := 0
		var occurrence := 0
		while x < route.footprints[-1].x + 700.:
			while section + 1 < route.spans.size() and x > route.footprints[section+1].x:
				section += 1
			var kind := str(route.spans[section]["kind"])
			var water := kind == "bridge" and chapter in [1,4,5]
			var choices: Array = ALONG_ROAD[chapter] if band == 0 else NEAR_ROAD[chapter]
			if water:
				choices = ON_WATER if band == 0 else []
			elif chapter == 2 and kind == "scaffold" and band == 0:
				choices = [M.GRANARY,M.LOOKOUT]
			elif chapter == 3 and kind == "roof" and band == 0:
				choices = [M.LANTERN_SHOP,M.MOONGATE]
			if not choices.is_empty():
				var motif: int = choices[occurrence%choices.size()]
				var width := rng.randf_range(620.,840.) if band == 0 else rng.randf_range(430.,590.)
				if motif in [M.SKIFF,M.FISHING_BOAT]: width *= .72
				var root_x := x
				if band==0 and not water and chapter in [1,4,5]:
					var first := section
					var last := section
					while first>0 and route.spans[first-1]["kind"]!="bridge": first-=1
					while last+1<route.spans.size() and route.spans[last+1]["kind"]!="bridge": last+=1
					# The sprite keeps its painted width as its centre travels in parallax.
					var footing := width*.5/MID_RATE+180.
					root_x=clampf(x,route.footprints[first].x+footing,route.footprints[last+1].x-footing)
				var site := {"x":root_x,"motif":motif,"width":width,"mirror":rng.randf()<.38,"base":_bank_height(root_x)}
				if water: site["water"] = float(route.bridge_water[route.footprints[section].x])
				if band == 0: middle.append(site)
				else: near.append(site)
				occurrence += 1
			x += rng.randf_range(1750.,2520.) if band == 0 else rng.randf_range(1350.,2110.)
	var start := -1800.
	var site_index := 0
	var water_before := NAN
	for i in range(route.spans.size()+1):
		var dry := i < route.spans.size()
		if dry:
			var kind := str(route.spans[i]["kind"])
			dry = not (kind=="bridge" and chapter in [1,4,5])
		if dry:
			if start == INF: start=route.footprints[i].x
		elif start != INF:
			var end := route.footprints[i].x
			if i==route.spans.size() and route.quay_end==Vector2.INF: end+=1500.
			var bank := PackedVector3Array()
			var water_after := float(route.bridge_water.get(route.footprints[i].x,water_before))
			var left_water := water_before if is_finite(water_before) else water_after
			var segments := maxi(1,ceili((end-start)/75.))
			for j in range(segments+1):
				var x := lerpf(start,end,float(j)/segments)
				while site_index+1 < middle.size() and absf(x-float(middle[site_index+1]["x"])) < absf(x-float(middle[site_index]["x"])):
					site_index+=1
				var y := _bank_height(x)
				if not middle.is_empty():
					var site := middle[site_index]
					var width := float(site["width"])
					var blend := 1.-smoothstep(width*.36,width*.64,absf(x-float(site["x"])))
					y=lerpf(y,float(site["base"]),blend)
				var shore := smoothstep(0.,310.,minf(x-start,end-x))
				var waterline := lerpf(left_water,water_after,float(j)/segments)
				bank.append(Vector3(x,lerpf(route.soil_height(x)+80.,y,shore),waterline))
			banks.append(bank)
			start=INF
		if not dry and i<route.spans.size():
			water_before=float(route.bridge_water[route.footprints[i].x])

func _bank_height(x: float) -> float:
	return terrain.soil_height(x)-68.+11.*sin(x*.0031)+4.*sin(x*.011)

func _plane_origin(view: Rect2, rate: float) -> float:
	var camera := get_viewport().get_camera_2d()
	return (view.get_center().x-camera.offset.x)*(1.-rate)

func _draw() -> void:
	var camera := get_viewport().get_camera_2d()
	if not camera: return
	var size := get_viewport_rect().size / camera.zoom
	var center := camera.get_screen_center_position()
	var view := Rect2(center-size*.5,size)
	draw_sites(self,view,false)
	draw_banks(view)

# The long bank and the buildings share a depth plane. Its crest covers their footings.
func draw_banks(view: Rect2) -> void:
	var row := mini(chapter-1,3)*.25+.003
	var origin := _plane_origin(view,MID_RATE)
	var tint: Color = MID_INKS[chapter]
	var shades := PackedColorArray([tint,tint,tint.darkened(.16),tint.darkened(.16)])
	for bank in banks:
		if origin+bank[-1].x*MID_RATE < view.position.x or origin+bank[0].x*MID_RATE > view.end.x: continue
		for i in range(1,bank.size()):
			var a := Vector2(origin+bank[i-1].x*MID_RATE,bank[i-1].y)
			var b := Vector2(origin+bank[i].x*MID_RATE,bank[i].y)
			if b.x < view.position.x: continue
			if a.x > view.end.x: break
			var low_a := Vector2(a.x,maxf(a.y+5.,terrain.soil_height(a.x)+36.))
			var low_b := Vector2(b.x,maxf(b.y+5.,terrain.soil_height(b.x)+36.))
			var ua := bank[i-1].x/880.
			var ub := bank[i].x/880.
			if is_finite(bank[i].z):
				# The opposite shore owns its foundation down to the river. The nearer
				# bridge may expose it through an arch while the two planes move apart.
				low_a.y=a.y+23.
				low_b.y=b.y+23.
				var foot_a := Vector2(a.x,maxf(low_a.y+2.,bank[i-1].z+20.))
				var foot_b := Vector2(b.x,maxf(low_b.y+2.,bank[i].z+20.))
				draw_primitive(PackedVector2Array([low_a,low_b,foot_b,foot_a]),shades,
					PackedVector2Array([Vector2(ua,.007),Vector2(ub,.007),Vector2(ub,.48),Vector2(ua,.48)]),RouteTerrain.BANK_FACES)
			draw_polygon(PackedVector2Array([a,b,low_b,low_a]),shades,
				PackedVector2Array([Vector2(ua,row),Vector2(ub,row),Vector2(ub,row+.23),
				Vector2(ua,row+.23)]),RouteTerrain.ROAD_SURFACES)

func draw_sites(canvas: CanvasItem, view: Rect2, foreground: bool) -> void:
	var rate := NEAR_RATE if foreground else MID_RATE
	var origin := _plane_origin(view,rate)
	for site: Dictionary in (near if foreground else middle):
		var x := origin+float(site["x"])*rate
		var width := float(site["width"])
		if x + width*.83 < view.position.x or x - width*.83 > view.end.x: continue
		var motif := int(site["motif"])
		var sheet: Texture2D = SHEETS[floori(motif/6.)]
		var tile := motif%6
		var cell := sheet.get_size()/Vector2(3,2)
		var region := Rect2((Vector2(tile%3,floori(tile/3.))*cell).round(),cell.floor()).grow(-1.)
		var height := width*region.size.y/region.size.x
		var y := float(site["base"])
		var root_fraction := .94
		if foreground:
			y = maxf(view.end.y+height*.065,terrain.soil_height(x)+view.size.y*.20)
		elif site.has("water"):
			# Boats belong to the far bank. The near bridge can occlude their hulls.
			y = float(site["water"])-8.
		else:
			y += 13.
			root_fraction = .86
		var mirror := -1. if site["mirror"] else 1.
		canvas.draw_set_transform(Vector2(x,y),0.,Vector2(mirror,1.))
		var ink: Color = NEAR_INKS[chapter] if foreground else MID_INKS[chapter]
		canvas.draw_texture_rect_region(sheet,Rect2(-width*.5,-height*root_fraction,width,height),region,ink)
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

func draw_near_bank(route: RouteTerrain, view: Rect2) -> void:
	var source: Rect2 = BANK_CUTS[mini(chapter-1,3)]
	var width := 1550. if chapter <= 2 else 1700.
	var height := width*source.size.y/source.size.x * 1.38
	var overlap := 110.
	var repeat_width := width-overlap
	var origin := _plane_origin(view,BANK_RATE)
	var first := floori((view.position.x-origin-overlap)/repeat_width)
	var last := floori((view.end.x-origin)/repeat_width)
	var y := view.end.y+16.
	var tex_size := BANKS.get_size()
	var uv := Rect2(source.position/tex_size,source.size/tex_size)
	var seam_u := uv.position.x+uv.size.x*overlap/width
	var ink: Color = NEAR_INKS[chapter]
	for tile in range(first,last+1):
		var x := origin+tile*repeat_width
		var top := Vector2(x,y-height)
		route.draw_primitive(PackedVector2Array([top,top+Vector2(overlap,0.),Vector2(x+overlap,y),Vector2(x,y)]),
			PackedColorArray([Color(ink,0.),ink,ink,Color(ink,0.)]),PackedVector2Array([uv.position,
			Vector2(seam_u,uv.position.y),Vector2(seam_u,uv.end.y),Vector2(uv.position.x,uv.end.y)]),BANKS)
		route.draw_texture_rect_region(BANKS,Rect2(x+overlap,y-height,width-overlap,height),
			Rect2(seam_u*tex_size.x,source.position.y,source.end.x-seam_u*tex_size.x,source.size.y),ink)
