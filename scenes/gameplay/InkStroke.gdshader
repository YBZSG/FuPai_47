shader_type canvas_item;
render_mode unshaded;
#include "res://scenes/gameplay/InkFields.gdshaderinc"

void fragment() {
	float tip = smoothstep(0.0,.12,UV.x)*smoothstep(0.0,.18,1.0-UV.x);
	float width = 1.0-abs(UV.y*2.0-1.0);
	COLOR.a *= tip * ink_band(width,.19,.14);
}
