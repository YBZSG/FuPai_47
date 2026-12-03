extends Control

var cg_key := ""

func _draw() -> void:
	var scene_key := cg_key.trim_suffix("_lead")
	var river := scene_key != "cg_lantern_map"
	var base: Texture2D = StoryArt.MARKET if scene_key == "cg_village_lamp_lost" else Ink.landscape(4)
	draw_texture_rect(base, Rect2(Vector2.ZERO, size), false, Color("979b9a") if river else Color("657074"))
	if not river:
		var paper := Rect2(size * Vector2(.18, .17), size * Vector2(.64, .48))
		draw_rect(paper, Ink.PAPER)
		var path := PackedVector2Array()
		for i in 65:
			var t := i / 64.0
			path.append(paper.position + paper.size * Vector2(.10 + t * .66, .66 - t * .36 + sin(t * TAU * 1.8) * .09))
		draw_polyline(path, Ink.BLACK, 5.0, true)
		draw_arc(path[-1], 29, 0, TAU, 38, Ink.RED, 5, true)
		draw_string(Ink.BRUSH, path[-1] + Vector2(38, 12), "明夜", HORIZONTAL_ALIGNMENT_LEFT, -1, 46, Ink.BLACK)
		return
	var final := scene_key == "cg_epilogue_two_boats"
	var figures := ["traveler","child"] if final else (["boy","boatman"] if scene_key == "cg_village_lamp_lost" else ["boatman","traveler"])
	for i in figures.size():
		var h := size.y * (.29 if figures[i] in ["child","boy"] else .42)
		draw_texture_rect(StoryArt.portrait(figures[i]), Rect2(Vector2(size.x * (.23 + .16*i)-h*.5, size.y*.66-h), Vector2(h,h)), false)
	for i in (2 if final else 1):
		var light := size * Vector2(.68 + .13*i, .53)
		draw_circle(light, 24.0, Color("f5bc5860"))
		draw_circle(light, 9.0, Color("ffd78e"))
		for j in 4:
			draw_line(light+Vector2(-12-j*2, 20+j*7), light+Vector2(10+j*2, 20+j*7), Color("e7b75b"), 2.0, true)
