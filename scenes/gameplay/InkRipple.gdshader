shader_type canvas_item;
render_mode unshaded;
#include "res://scenes/gameplay/InkFields.gdshaderinc"

varying vec4 ripple_data;

void vertex() {
	ripple_data = COLOR;
}

void fragment() {
	// Progress t is packed into ripple_data.a (0.002..0.998) so one material renders all hits.
	float t = clamp(ripple_data.a, 0.001, 0.999);
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float angle = safe_atan2(p.y, p.x);
	// Xuan-paper radial ink-bleed distortion (deterministic, GPU-consistent).
	float bleed = (ink_value_noise(vec2(cos(angle) * 2.6 + t * 1.4, sin(angle) * 2.6) + p * 3.2) - 0.5) * 0.11;
	float rd = r + bleed;

	// Disney asymmetric expansion: snappy initial burst followed by gentle paper-soak settle.
	float ease1 = 1.0 - pow(1.0 - t, 2.5);
	float radius1 = mix(0.14, 0.88, ease1);
	float thick1 = mix(0.11, 0.032, t);
	float aa = max(0.014, fwidth(r) * 1.4);
	float ring1 = 1.0 - smoothstep(thick1 * 0.35, thick1 + aa, abs(rd - radius1));
	float fade1 = pow(1.0 - t, 1.55) * smoothstep(0.0, 0.07, t);

	// Secondary trailing ink echo ring (follow-through).
	float t2 = clamp((t - 0.14) / 0.86, 0.0, 1.0);
	float radius2 = mix(0.10, 0.64, 1.0 - pow(1.0 - t2, 2.0));
	float ring2 = (1.0 - smoothstep(0.012, 0.048 + aa, abs(rd - radius2))) * step(0.14, t) * pow(1.0 - t2, 1.4) * 0.52;

	// Calligraphic broken-ink modulation around the ring circumference.
	float brush_var = smoothstep(0.18, 0.78, ink_value_noise(vec2(cos(angle) * 4.0, sin(angle) * 4.0) + 7.3));
	float alpha = (ring1 * fade1 + ring2) * mix(0.45, 1.0, brush_var) * 0.44;
	// Subtle bright inner lip on primary ring peak.
	vec3 tint = mix(ripple_data.rgb, vec3(1.0, 0.95, 0.82), ring1 * (1.0 - t) * 0.25);
	COLOR = vec4(tint, clamp(alpha, 0.0, 0.48));
}
