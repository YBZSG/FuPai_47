shader_type canvas_item;
render_mode unshaded;
#include "res://scenes/gameplay/InkFields.gdshaderinc"

global uniform float beat_pulse;

uniform int chapter;
uniform float clock;

void fragment() {
	vec2 p = UV;
	if (chapter == 1 || chapter >= 4) {
		float water = smoothstep(.63, .86, p.y);
		float amp = .0008 * (1.0 + .18 * beat_pulse);
		p.x += amp * water * sin(110. * p.y - clock * 1.4 + 3. * sin(p.x * 8.));
	}
	vec3 ink = texture(TEXTURE, p).rgb;
	float luma = dot(ink, vec3(.24, .61, .15));
	// Authentic Xuan-paper fiber texture on the painted backdrop.
	float fiber = xuan_paper_grain(UV * vec2(240.0, 135.0));
	ink *= 1.0 + fiber * smoothstep(.18, .88, luma) * .030;
	if (chapter == 3 || chapter == 5) {
		float warm = smoothstep(.08, .28, ink.r - ink.b);
		float breathe = .55 + .35 * sin(clock * 2.7 + p.x * 26.) + .18 * beat_pulse;
		ink += vec3(.058, .029, .005) * warm * breathe;
	}
	COLOR = vec4(dither_tpdf(ink, FRAGCOORD.xy), 1.);
}
