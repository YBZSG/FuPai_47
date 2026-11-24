class_name InkVerdict
extends Control

const EM := 202
var text := ""
var pigment := Ink.BLACK

func _draw() -> void:
	if text.is_empty(): return
	var font := get_theme_font("font")
	# 五个实测字框的中心均在横向 0.50 em、基线上方 0.354 em。
	var baseline := size*.5 + Vector2(-.50,.354)*EM
	draw_string_outline(font,baseline,text,HORIZONTAL_ALIGNMENT_LEFT,-1,EM,3,Color("#f6efdeed"))
	draw_string(font,baseline,text,HORIZONTAL_ALIGNMENT_LEFT,-1,EM,pigment)

