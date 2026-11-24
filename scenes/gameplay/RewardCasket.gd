class_name RewardCasket
extends BaseButton

const FILM := preload("res://assets/art/reward_casket.png")
const BAMBOO := preload("res://assets/art/reward_bamboo_print.png")
const FRAMES := 36
const FPS := 24
const CELL := Vector2(480,384)

var opened := 0.0:
	set(value):
		opened = value
		queue_redraw()
var caption := "开匣":
	set(value):
		caption = value
		queue_redraw()
var screening := false
var bamboo := false

func _ready() -> void:
	accessibility_name = "开匣"
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for event: Signal in [mouse_entered,mouse_exited,focus_entered,focus_exited]:
		event.connect(queue_redraw)

func _draw() -> void:
	var index := mini(FRAMES-1,floori(opened*FRAMES))
	var offset := Vector2(index%6,floori(index/6.0))*CELL
	var frame := Rect2(Vector2.ZERO,CELL)
	if not screening and index==0: frame = Rect2(0,143,480,213)
	var available := Vector2(size.x,size.y-47)
	var scale_factor := minf(available.x/frame.size.x,available.y/frame.size.y)
	var extent := frame.size*scale_factor
	var corner := (available-extent)*.5
	draw_texture_rect_region(FILM,Rect2(corner,extent),Rect2(offset+frame.position,frame.size))
	if bamboo and index >= 14:
		var tile := Vector2(56,140)
		var patch := Rect2(corner+Vector2(200,145)*scale_factor,tile*scale_factor)
		draw_texture_rect_region(BAMBOO,patch,Rect2(Vector2(index%6,floori(index/6.0))*tile,tile))
	if caption.is_empty(): return
	var color := Ink.RED if not disabled and (has_focus() or is_hovered()) else Ink.BLACK
	var font_size := 47 if screening else 34
	draw_string(Ink.BRUSH,Vector2(0,size.y-10),caption,HORIZONTAL_ALIGNMENT_CENTER,size.x,font_size,color)
	if not disabled and has_focus():
		Brush.line(self,Vector2(size.x*.40,size.y-4),Vector2(size.x*.60,size.y-4),3,Ink.RED)
