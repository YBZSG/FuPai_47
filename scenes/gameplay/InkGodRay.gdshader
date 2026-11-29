shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://scenes/gameplay/InkFields.gdshaderinc"

global uniform float beat_pulse;
global uniform float fever_blend;

uniform vec4 ray_color : source_color = vec4(0.98, 0.90, 0.72, 1.0);
uniform float intensity = 0.14;
uniform float clock = 0.0;

void fragment() {
	// Soft shaft cross-section (narrower near canopy source UV.y=0, diffusing softly downward).
	float spread = mix(0.28, 0.48, UV.y);
	float across = 1.0 - smoothstep(0.04, spread, abs(UV.x - 0.5));
	float vertical = smoothstep(0.0, 0.24, UV.y) * (1.0 - smoothstep(0.55, 1.0, UV.y));

	// Soft grazing-angle fade so quads stay volumetric when the camera pans.
	float view_fade = pow(clamp(abs(dot(safe_normalize(NORMAL), VIEW)), 0.0, 1.0), 1.35);

	// Sub-shafts + gently drifting sunlit motes (incommensurate speeds, zero mechanical loop).
	float shafts = 0.62 + 0.38 * ink_value_noise(vec2(UV.x * 9.0 + clock * 0.05, UV.y * 1.4 - clock * 0.03));
	float motes = smoothstep(0.76, 0.94, ink_value_noise(vec2(UV.x * 22.0 - clock * 0.09, UV.y * 16.0 - clock * 0.14)));

	float breath = 1.0 + 0.14 * beat_pulse + 0.22 * fever_blend;
	vec3 tint = mix(ray_color.rgb, vec3(1.0, 0.85, 0.48), fever_blend * 0.35);
	float alpha = across * vertical * view_fade * (shafts + motes * 0.35) * intensity * breath;
	ALBEDO = tint;
	ALPHA = clamp(alpha, 0.0, 0.45);
}
