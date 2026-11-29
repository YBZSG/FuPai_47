class_name RewardCasket
extends BaseButton

const FILM := preload("res://assets/art/reward_casket.png")
const PAPER_TRACK := preload("res://assets/art/seals/casket_paper.tres")
const FRAMES := 36
const FPS := 24
const CELL := Vector2(480,384)

var opened := 0.0:
	set(value):
		opened = value
		queue_redraw()
var unfolded := 0.0:
	set(value):
		unfolded = value
		queue_redraw()
var caption := "开匣":
	set(value):
		caption = value
		queue_redraw()
var screening := false
var chapter := 0

func _ready() -> void:
	accessibility_name = "开匣"
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
	if unfolded < 1.0:
		draw_texture_rect_region(FILM,Rect2(corner,extent),Rect2(offset+frame.position,frame.size),Color(Color.WHITE,1.0-unfolded))
	if index >= 15:
		# The Blender camera projects the four corners of this print onto the moving paper.
		var pose: Transform2D = PAPER_TRACK.track_get_key_value(0,index)
		var surface := Transform2D(pose.x*scale_factor,pose.y*scale_factor,corner+pose.origin*scale_factor)
		var side := minf(available.x,available.y)*(.64 if screening else .94)
		var facing := Transform2D(Vector2.RIGHT*side,Vector2.DOWN*side,(available-Vector2.ONE*side)*.5)
		draw_set_transform_matrix(surface.interpolate_with(facing,unfolded))
		var ink := Campaign.seal_prints[chapter]
		var part := Vector2(1.,smoothstep(14.,23.,float(index)))
		draw_texture_rect_region(ink,Rect2(Vector2.ZERO,part),Rect2(Vector2.ZERO,ink.get_size()*part),Color("#eadbc0").lerp(Color.WHITE,unfolded))
		draw_set_transform(Vector2.ZERO)
	if caption.is_empty(): return
	var color := Ink.RED if not disabled and (has_focus() or is_hovered()) else Ink.BLACK
	var font_size := 47 if screening else 34
	draw_string(Ink.BRUSH,Vector2(0,size.y-10),caption,HORIZONTAL_ALIGNMENT_CENTER,size.x,font_size,color)
	if not disabled and has_focus():
		Brush.line(self,Vector2(size.x*.40,size.y-4),Vector2(size.x*.60,size.y-4),3,Ink.RED)
