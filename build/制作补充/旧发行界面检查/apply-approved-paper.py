from pathlib import Path
root = Path(r"H:\FuPai-Release-0.5.2\source")
layout_path = root / "scenes/menu/MenuLayout.gd"
text = layout_path.read_text(encoding="utf-8")
text = text.replace(
    '''const PAPER_BACKGROUND := Color("#f1eee6")
const COVER_TINT := Color(1.027, 1.014, .978, 1.0)''',
    '''const PAPER_BACKGROUND := Color("#eee6d6")
const PAPER_MIST := Color("#e3dbc9")
const COVER_TINT := Color(1.055, 1.014, .918, 1.0)
const IDLE_TINT := Color(.986, .951, .900, 1.0)''',
    1,
)
start = text.index("static func paper_panel(")
end = text.index("static func focus_line(", start)
text = text[:start] + text[end:]
layout_path.write_text(text, encoding="utf-8", newline="\n")
for rel, before, after in (
    ("scenes/loading/Boot.gd", "Layout.COVER_TINT", "Layout.IDLE_TINT"),
    ("project.godot", "boot_splash/bg_color=Color(0.9451, 0.9333, 0.902, 1)", "boot_splash/bg_color=Color(0.9333, 0.902, 0.8392, 1)"),
    ("scenes/loading/LoadingScreen.tscn", "color = Color(0.961, 0.929, 0.875, 1)", "color = Color(0.9333, 0.902, 0.8392, 1)"),
):
    path = root / rel
    text = path.read_text(encoding="utf-8")
    if text.count(before) != 1:
        raise RuntimeError(f"Expected one paper color in {rel}")
    path.write_text(text.replace(before, after, 1), encoding="utf-8", newline="\n")
