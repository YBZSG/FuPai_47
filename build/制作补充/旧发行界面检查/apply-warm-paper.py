from pathlib import Path

project = Path(r"H:\FuPai-Release-0.5.2\source")

def patch(path: str, changes: dict[str, str]) -> None:
    file = project / path
    text = file.read_text(encoding="utf-8")
    for old, new in changes.items():
        if text.count(old) != 1:
            raise ValueError(f"Expected exactly one match in {path}: {old}")
        text = text.replace(old, new, 1)
    with file.open("w", encoding="utf-8", newline="\n") as output:
        output.write(text)

patch("scenes/menu/MenuLayout.gd", {
    'const TEXT := Color("#252925")': 'const TEXT := Color("#272822")',
    'const SUBTLE := Color("#575e58")': 'const SUBTLE := Color("#5b5b53")',
    'const INACTIVE := Color("#777c76")': 'const INACTIVE := Color("#77776c")',
    'const PAPER := Color("#faf8f1")': '''const PAPER := Color("#faf8f1")
const PAPER_BACKGROUND := Color("#f1eee6")
const COVER_TINT := Color(1.027, 1.014, .978, 1.0)''',
    '\nstatic func focus_line()': '''
static func paper_panel() -> StyleBoxFlat:
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(PAPER_BACKGROUND, .96)
	paper.border_color = Color("#dad3c4")
	paper.set_border_width_all(1)
	paper.set_corner_radius_all(4)
	paper.shadow_color = Color(TEXT, .24)
	paper.shadow_size = 15
	paper.set_content_margin_all(48)
	return paper


static func focus_line()''',
})
patch("scenes/menu/MainMenu.gd", {
    '\tlandscape_ink.shader = preload("res://scenes/menu/InkBreath.gdshader")': '''
	landscape_ink.shader = preload("res://scenes/menu/InkBreath.gdshader")
	landscape_ink.set_shader_parameter("paper_color", Layout.PAPER_BACKGROUND)'''.lstrip("\n"),
    '\tbg.material = null if on_cover else landscape_ink': '''
	bg.material = null if on_cover else landscape_ink
	bg.self_modulate = Layout.COVER_TINT if on_cover else Color.WHITE'''.lstrip("\n"),
})
patch("scenes/menu/InkBreath.gdshader", {
    'uniform float breath = 0.;': 'uniform float breath = 0.;\nuniform vec4 paper_color : source_color;',
    '	COLOR = vec4(mix(vec3(0.945, 0.945, 0.924), vec3(grey), strength), 1.0);': '''
	vec3 ink_on_paper = grey * vec3(1.012, 1.0, 0.982);
	COLOR = vec4(mix(paper_color.rgb, ink_on_paper, strength), 1.0);'''.lstrip("\n"),
})
patch("scenes/loading/Boot.gd", {
    'extends Control\n': 'extends Control\n\nconst Layout := preload("res://scenes/menu/MenuLayout.gd")\n',
    'func _ready() -> void:\n': '''func _ready() -> void:
	$Paper.color = Layout.PAPER_BACKGROUND
	$Backdrop/InkRiver.self_modulate = Layout.COVER_TINT
''',
})
patch("project.godot", {
    'boot_splash/bg_color=Color(0.961, 0.929, 0.875, 1)': 'boot_splash/bg_color=Color(0.9451, 0.9333, 0.902, 1)',
})
patch("scenes/gameplay/HUD.gd", {
    'const HP_SEGMENTS: int = 10': '''const HP_SEGMENTS: int = 10
const MenuLayout := preload("res://scenes/menu/MenuLayout.gd")''',
    '\t_pause_panel = _build_center_panel(root, "歇一拍", "")': '''
	_pause_panel = _build_center_panel(root, "歇一拍", "")
	_pause_panel.add_theme_stylebox_override("panel", MenuLayout.paper_panel())
	_pause_panel.offset_left = -367
	_pause_panel.offset_right = 367'''.lstrip("\n"),
    '\tp_vbox.move_child(_stage_label,1)\n\t_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER': '''
	p_vbox.move_child(_stage_label, 1)
	_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_label.add_theme_font_override("font", MenuLayout.BODY)
	var pause_rule := ColorRect.new()
	pause_rule.color = MenuLayout.RED
	pause_rule.custom_minimum_size = Vector2(52, 3)
	pause_rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pause_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p_vbox.add_child(pause_rule)
	p_vbox.move_child(pause_rule, 2)'''.lstrip("\n"),
    '\tp_vbox.add_child(leave)\n\t_pause_panel.visible = false': '''
	p_vbox.add_child(leave)
	for button: Button in [_resume_btn, _diff_btn, _fever_mode_btn, water_quality, restart_btn, _pause_practice, leave]:
		button.custom_minimum_size.x = 310
		button.add_theme_stylebox_override("focus", Ink.brush_fill(.95))
		button.add_theme_color_override("font_color", MenuLayout.TEXT)
		button.add_theme_color_override("font_focus_color", MenuLayout.PAPER)
	_pause_panel.visible = false'''.lstrip("\n"),
    '\t_practice_panel = _build_center_panel($RootControl, "乐句练习", "")': '''
	_practice_panel = _build_center_panel($RootControl, "乐句练习", "")
	_practice_panel.add_theme_stylebox_override("panel", MenuLayout.paper_panel())'''.lstrip("\n"),
})
patch("README.md", {
    "设置按演奏、画面和音频分组。": "设置按演奏、画面和音频分组，关卡暂停页也统一为微暖灰白和墨痕选中态。",
})
