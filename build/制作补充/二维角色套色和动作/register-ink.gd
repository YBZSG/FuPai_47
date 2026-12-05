extends SceneTree

func _initialize() -> void:
	var p := OS.get_cmdline_user_args()[0]
	var sheet := Image.load_from_file(p + "/stockade_guard_motion.png")
	var mask := Image.load_from_file(p + "/skin-matte.png")
	var master := Image.load_from_file(OS.get_cmdline_user_args()[1])
	var ink := master.get_pixel(643, 300)
	for y in sheet.get_height():
		for x in sheet.get_width():
			var coverage := mask.get_pixel(x, y).r
			if coverage == 0.0: continue
			var c := sheet.get_pixel(x, y)
			var tone := float(max(c.r, c.g, c.b)) * 255.0 / 36.0
			var color := Color(ink.r*tone, ink.g*tone, ink.b*tone, c.a)
			sheet.set_pixel(x, y, c.lerp(color, coverage))
	print("Ink master ",ink, " | corrected face ",sheet.get_pixel(210,99))
	var err := sheet.save_png(p + "/guard-registered.png")
	quit(err)
