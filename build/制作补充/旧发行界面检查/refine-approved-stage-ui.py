from pathlib import Path
root = Path(r"H:\FuPai-Release-0.5.2\source")

def edit(rel: str, changes: dict[str, str]) -> None:
    file = root / rel
    text = file.read_text(encoding="utf-8")
    for old, new in changes.items():
        if text.count(old) != 1:
            raise ValueError(f"Unexpected target: {rel} {old}")
        text = text.replace(old, new, 1)
    file.write_text(text, encoding="utf-8", newline="\n")

edit("scenes/gameplay/StagePaper.gdshader", {
    "smoothstep(0.235, 0.495, edge)": "smoothstep(0.214, 0.434, edge)",
    "vec3 paper = paper_color.rgb * (": "vec3 paper = paper_color.rgb * vec3(1.0, 0.978, 0.950) * (",
    "vec2(0.50, 0.65)": "vec2(0.492, 0.65)",
})
edit("scenes/gameplay/HUD.gd", {
    "\tadd_child(root)\n\n\tif GameManager.endless:": """	add_child(root)

	var performance := Control.new()
	performance.name = "Performance"
	performance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(performance)
	performance.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	if GameManager.endless:""",
    "root.add_child(_blood_edges)": "performance.add_child(_blood_edges)",
    "root.add_child(margin)": "performance.add_child(margin)",
    "root.add_child(_judge_label)": "performance.add_child(_judge_label)",
    "root.add_child(_judge_detail_label)": "performance.add_child(_judge_detail_label)",
    "root.add_child(hints)": "performance.add_child(hints)",
    "root.add_child(_fever_orb)": "performance.add_child(_fever_orb)",
    """	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.hide()
	_build_pause_menu(root)""": """	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.hide()
	_curtain.visibility_changed.connect(func() -> void:
		performance.modulate.a = .30 if _curtain.visible else 1.0)
	_build_pause_menu(root)""",
    """	_casket.anchor_left = .50
	_casket.anchor_right = .50
	_casket.anchor_top = .52
	_casket.anchor_bottom = .52
	_casket.offset_left = -344.0
	_casket.offset_right = 344.0
	_casket.offset_top = -280.0
	_casket.offset_bottom = 240.0""": """	_casket.anchor_left = .486
	_casket.anchor_right = .486
	_casket.anchor_top = .52
	_casket.anchor_bottom = .52
	_casket.offset_left = -315.0
	_casket.offset_right = 315.0
	_casket.offset_top = -212.0
	_casket.offset_bottom = 246.0""",
})
edit("README.md", {
    "设置按演奏、画面和音频分组，关卡暂停页也统一为微暖灰白和墨痕选中态。":
    "设置按演奏、画面和音频分组。待机、首页和关卡界面沿用对白的暖宣纸色，暂停菜单融入左侧山雾，首次通关时漆匣在场景里开盖显符。",
})
