shader_type canvas_item;
render_mode unshaded;
#include "res://scenes/gameplay/InkFields.gdshaderinc"

global uniform float beat_pulse;

void fragment() {
	float tip = smoothstep(0.0, .12, UV.x) * smoothstep(0.0, .18, 1.0 - UV.x);
	float width = 1.0 - abs(UV.y * 2.0 - 1.0);
	float bristle = ink_value_noise(vec2(UV.x * 5.5, UV.y * 28.0));
	float dry = mix(1.0, smoothstep(0.22, 0.68, bristle), smoothstep(0.35, 0.92, UV.x) * (1.0 - width) * 0.68);
	float edge = ink_band(width + (bristle - 0.5) * 0.06, .19 - .025 * beat_pulse, .14);
	COLOR.a *= tip * edge * dry;
}
