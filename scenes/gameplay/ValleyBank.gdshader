shader_type canvas_item;
render_mode unshaded;

uniform float field_start;
uniform float field_width;
uniform float wind_phase;
varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

void fragment() {
	float x = field_start + UV.x * field_width;
	float lift = 1.0 - UV.y;
	x += 0.003 * lift * lift * sin(wind_phase + x * 5.0);
	float y = UV.y - lift * (0.08 * sin(x * 2.7) + 0.02 * sin(x * 6.3 + wind_phase));
	// Overlap the ends of the bank so leaves cross the tile boundary.
	const float period = 0.82;
	float u = mod(x, period);
	float blend = smoothstep(0.0, 1.0 - period, u);
	vec4 left = texture(TEXTURE, vec2(min(u + period, 1.0), y));
	vec4 right = texture(TEXTURE, vec2(u, y));
	float alpha = mix(left.a, right.a, blend);
	vec3 pigment = mix(left.rgb * left.a, right.rgb * right.a, blend) / max(alpha, 0.0001);
	COLOR = vec4(pigment, alpha * opacity);
}
