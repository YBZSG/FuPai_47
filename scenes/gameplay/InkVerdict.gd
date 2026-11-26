class_name InkVerdict
extends Control

const EM := 202
var text := ""
var pigment := Ink.BLACK

func _draw() -> void:
	if text.is_empty(): return
	if text == "斩":
		var mark := Rect2((size-Vector2.ONE*EM)*.5,Vector2.ONE*EM)
		for side: Vector2 in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
			draw_texture_rect(Ink.ZHAN,Rect2(mark.position+side*2.,mark.size),false,Color("#f6efdeed"))
		draw_texture_rect(Ink.ZHAN,mark,false,pigment)
		return
	var font := get_theme_font("font")
	# 文字判定按墨迹框居中。
	var baseline := size*.5 + Vector2(-.50,.354)*EM
	draw_string_outline(font,baseline,text,HORIZONTAL_ALIGNMENT_LEFT,-1,EM,3,Color("#f6efdeed"))
	draw_string(font,baseline,text,HORIZONTAL_ALIGNMENT_LEFT,-1,EM,pigment)

