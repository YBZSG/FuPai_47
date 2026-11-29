shader_type canvas_item;
render_mode unshaded;
#include "res://scenes/gameplay/InkFields.gdshaderinc"

global uniform float beat_pulse;
global uniform float fever_blend;

varying vec4 stroke_color;
void vertex() { stroke_color = COLOR; }
void fragment() {
	// Generated brush texture provides silhouette; procedural feibai adds calligraphic speed & edge glint.
	float base_a = texture(TEXTURE, UV).a;
	float across = abs(UV.y - 0.55) / 0.35;
	float bristle = ink_value_noise(vec2(UV.x * 4.2, UV.y * 36.0));
	float fine = ink_value_noise(vec2(UV.x * 8.5 + 13.7, UV.y * 64.0));
	float streaks = bristle * 0.65 + fine * 0.35;
	// Wet saturated head (UV.x < 0.20), dry-brush feibai gaps across mid/outer bristles, scattered dry tail.
	float dry_zone = smoothstep(0.16, 0.72, UV.x) * smoothstep(0.22, 0.92, across);
	float tail_break = smoothstep(0.76, 0.98, UV.x);
	float feibai = smoothstep(0.24 * dry_zone + 0.32 * tail_break, 0.62 * dry_zone + 0.68 * tail_break + 0.08, streaks);
	float coverage = base_a * mix(1.0, feibai, clamp(dry_zone * 0.72 + tail_break * 0.55, 0.0, 0.88));
	// Razor-sharp inner blade core glint (amplified gently during Fever and on-beat).
	float spine = (1.0 - smoothstep(0.02, 0.22, across)) * smoothstep(0.06, 0.30, UV.x) * (1.0 - smoothstep(0.74, 0.98, UV.x));
	vec3 core_tint = mix(vec3(1.0, 0.96, 0.84), vec3(1.0, 0.84, 0.42), fever_blend * 0.65);
	vec3 ink = mix(stroke_color.rgb, core_tint, spine * (0.26 + 0.22 * fever_blend + 0.08 * beat_pulse));
	COLOR = vec4(ink, stroke_color.a * coverage);
}
