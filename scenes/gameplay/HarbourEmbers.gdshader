shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

global uniform float beat_pulse;
global uniform float fever_blend;

uniform sampler2D embers : source_color, filter_linear_mipmap, repeat_disable;
uniform float intensity = 1.;
varying float fireside;

void vertex() {
	fireside = (MODEL_MATRIX * vec4(VERTEX, 1.)).x * .27;
}

void fragment() {
	float lift = smoothstep(.12, .84, 1. - UV.y);
	vec2 brush = UV;
	// Asymmetric buoyancy sway + secondary harmonic flicker (non-mechanical fire motion).
	brush.x -= lift * (.012 * sin(TIME * .83 + fireside) + .007 * sin(TIME * 1.49 + UV.y * 6.2) + .003 * cos(TIME * 2.63 - UV.y * 9.0));
	brush.y += lift * .004 * sin(TIME * 1.92 + fireside * 1.7);
	vec4 paint = texture(embers, clamp(brush, vec2(.002), vec2(.998)));
	float glow = smoothstep(.06, .37, paint.r - paint.b);
	float flicker = (.40 + .075 * sin(TIME * 3.4 + fireside) + .035 * sin(TIME * 5.9 + fireside * 2.3)) * (1.0 + .22 * beat_pulse + .24 * fever_blend);
	ALBEDO = mix(paint.rgb * vec3(.68,.81,.92), paint.rgb * vec3(1.14,.98,.80), glow);
	EMISSION = glow * paint.rgb * flicker;
	ALPHA = intensity * paint.a * mix(.78, 1., glow);
}
