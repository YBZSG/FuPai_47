class_name ChapterFighter
extends RefCounted

const ART := preload("res://assets/art/chapter_fighters.png")
const RIGS := preload("res://assets/art/chapter_fighter_rigs.json")
const FORMS := [&"thrower",&"keeper",&"captain",&"knife",&"horse",&"general"]
# One set of painted vertices per costume. Drawing submits a copy to each canvas item.
static var cast: Dictionary[StringName,ValleyPuppet] = {}
var actor: ValleyPuppet
var horse: ValleyPuppet
var launch_from := Vector2.ZERO
var finale := false
var hand := Vector2.ZERO

static func puppet(form: StringName) -> ValleyPuppet:
	if not cast.has(form):
		var i := FORMS.find(form)
		cast[form] = ValleyPuppet.new(form,ART,RIGS,Vector2(i%3,floori(i/3.))*512.)
	return cast[form]

func _init(chapter: int,kind: String,launch: Vector2,last: bool) -> void:
	launch_from = launch
	finale = last and chapter==5
	var form := &"thrower"
	match chapter:
		1: form = &"keeper" if kind in ["pole","elite"] else &"thrower"
		2: form = &"captain" if kind!="archer_volley" else &"thrower"
		3: form = &"knife"
		4,5:
			if kind in ["pole","elite"]:
				form = &"general"
				horse = puppet(&"horse")
	actor = puppet(form)

func paint(canvas: Node2D, note: NoteObject, contact: Vector2, opacity: float) -> void:
	var ms := Conductor.song_time_ms
	var beat := float(note.note_data["time_ms"])
	var kind: String = note.note_data["type"]
	if kind=="parry":
		for arrow: Dictionary in note.note_data["volley"]:
			beat = float(arrow["time_ms"])-NoteObject.ARROW_FLIGHT_MS
			if beat+145.>=ms: break
	elif kind=="slash":
		for sub: Dictionary in note.note_data["sub_hits"]:
			beat = float(sub["time_ms"])
			if beat+150.>=ms: break
	var age := ms-beat
	var hit_age := ms-note.feedback_ms
	var hit := smoothstep(0.,76.,hit_age)*(1.-smoothstep(98.,365.,hit_age)) if note._grade!="miss" else 0.
	var prep := smoothstep(-630.,-176.,age)*(1.-smoothstep(-140.,-20.,age))
	var stroke := smoothstep(-134.,8.,age)*(1.-smoothstep(65.,365.,age))
	if actor.form_name==&"captain":
		prep = smoothstep(-720.,-295.,age)*(1.-smoothstep(-90.,5.,age))
		stroke = smoothstep(-80.,14.,age)*(1.-smoothstep(105.,400.,age))
	var brace := (1.+.22*sin(ms*.013)) if kind=="hold" and note.note_data["state"]=="active" else 0.
	var flight := 0.
	if not horse and launch_from.length_squared()>100.:
		flight = smoothstep(-560.,-38.,ms-float(note.note_data["time_ms"]))
	var sway := sin(ms*.0054+int(note.note_data["id"])*1.61)
	var hip := Vector2(10.*prep-23.*stroke+24.*hit,4.*sway+7.*prep-5.*stroke+9.*brace)
	var chest := hip+Vector2(13.*prep-20.*stroke+24.*hit+10.*brace,4.*prep-9.*hit)
	var head := chest+Vector2(9.*prep-5.*stroke+11.*hit,-4.*prep)
	var blade_angle := .33*prep-.62*stroke+.37*hit
	if actor.form_name==&"captain": blade_angle=.60*prep-1.19*stroke+.36*hit
	if actor.form_name==&"knife": blade_angle=-.32*prep+.70*stroke+.20*hit
	var grip := chest+Vector2(24.*prep-43.*stroke+14.*hit,-24.*prep+15.*stroke)
	var rear := chest+Vector2(17.*prep-28.*stroke+16.*hit,-20.*prep+21.*stroke)
	if actor.form_name==&"keeper":
		grip += Vector2(-15.*brace,6.*brace)
		var separation := actor.anchor[ValleyPuppet.HAND]-actor.anchor[ValleyPuppet.GRIP]
		rear = grip+separation.rotated(blade_angle)-separation
	if actor.form_name==&"thrower":
		rear = chest+Vector2(28.*prep-91.*stroke,-31.*prep-23.*stroke)
	actor.joint(ValleyPuppet.HIP,hip)
	actor.joint(ValleyPuppet.CHEST,chest,.10*prep-.12*stroke+.13*hit)
	actor.joint(ValleyPuppet.HEAD,head,.07*prep-.075*stroke+.17*hit)
	actor.joint(ValleyPuppet.RIBBON,head+Vector2(4.*sway+17.*stroke,7.*sway-13.*hit),.12*stroke)
	actor.joint(ValleyPuppet.SLEEVE,chest.lerp(grip,.57),blade_angle*.38)
	actor.joint(ValleyPuppet.GRIP,grip,blade_angle)
	actor.joint(ValleyPuppet.ELBOW,chest.lerp(rear,.62),-.12*prep+.19*hit)
	actor.joint(ValleyPuppet.HAND,rear,blade_angle if actor.form_name==&"keeper" else -.37*stroke)
	actor.joint(ValleyPuppet.HEM,hip+Vector2(7.*sway+22.*stroke,4.*prep),.08*sway-.16*hit)
	var seat := Vector2.ZERO
	var origin := contact+Vector2(41.,0.)+launch_from*(1.-flight)
	if horse:
		var gait := canvas.global_position.x/137.*TAU
		var stride := sin(gait)
		var nod := Vector2(6.*stride-12.*stroke,-7.*sway+9.*hit)
		horse.joint(ValleyPuppet.HIP,Vector2(0,5.*sin(gait*2.)))
		horse.joint(ValleyPuppet.CHEST,nod*.4)
		for j in [ValleyPuppet.HEAD,ValleyPuppet.RIBBON,ValleyPuppet.SLEEVE,ValleyPuppet.GRIP]:
			horse.joint(j,nod,.045*stride-.09*hit)
		horse.joint(ValleyPuppet.HEM,Vector2(5.*sway,-9.*stride),.12*sway)
		horse.joint(ValleyPuppet.KNEE_R,Vector2(-15.*stride,-13.*maxf(0.,stride)))
		horse.joint(ValleyPuppet.FOOT_R,Vector2(-43.*stride,-23.*maxf(0.,cos(gait))))
		horse.joint(ValleyPuppet.ELBOW,nod*.36)
		horse.joint(ValleyPuppet.HAND,Vector2(16.*stride,-12.*maxf(0.,stride)))
		horse.joint(ValleyPuppet.KNEE_L,Vector2(21.*stride,-17.*maxf(0.,-stride)))
		horse.joint(ValleyPuppet.FOOT_L,Vector2(45.*stride,-25.*maxf(0.,-cos(gait))))
		origin=contact
		horse.draw(canvas,Transform2D(0.,Vector2.ONE*.49,0.,origin-Vector2(245,466)*.49),Color(Color.WHITE,opacity))
		seat=Vector2(0,-82.+sin(gait*2.)*2.6)
	var drop := smoothstep(0.,360.,hit_age) if finale and note.note_data["state"]=="completed" else 0.
	var tuck := maxf(flight,1.-drop if horse else 0.)
	actor.joint(ValleyPuppet.KNEE_L,hip*.48+Vector2(26.,-23.)*tuck)
	actor.joint(ValleyPuppet.KNEE_R,hip*.44+Vector2(-36.,-16.)*tuck)
	actor.joint(ValleyPuppet.FOOT_L,Vector2(58.,-38.)*tuck)
	actor.joint(ValleyPuppet.FOOT_R,Vector2(-55.,-50.)*tuck+Vector2(13.,-7.)*hit)
	var scale_factor := .355 if horse else .395
	var frame := Transform2D(.66*drop,Vector2.ONE*scale_factor,0.,origin+seat+Vector2(82.*drop,76.*drop))
	frame.origin -= frame.basis_xform(Vector2(255,477))
	actor.draw(canvas,frame,Color(Color.WHITE,opacity))
	hand = frame*(actor.anchor[ValleyPuppet.HAND]+rear)
