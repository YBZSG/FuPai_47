shader_type canvas_item;
render_mode unshaded;

uniform float ink : hint_range(0.0, 1.0) = 0.0;
uniform vec4 paper : source_color = vec4(0.944, 0.852, 0.742, 1.0);
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	// Only the painted reflections below the two lanterns move.
	float lantern_x = min(abs(UV.x - 0.612), abs(UV.x - 0.800));
	float water = (1.0 - smoothstep(0.012, 0.049, lantern_x))
		* smoothstep(0.734, 0.762, UV.y) * (1.0 - smoothstep(0.83, 0.94, UV.y));
	float ripple = sin(UV.y * 215.0 - TIME * 1.6) + 0.45 * sin(UV.y * 361.0 + TIME);
	vec3 painted = texture(TEXTURE, UV + vec2(water * ripple * 0.0013, 0.0)).rgb;
	float value = dot(painted, vec3(0.299, 0.587, 0.114));
	float edge = 0.62 * (1.0 - UV.x) + 0.18 * (1.0 - UV.y) + 0.14 * value;
	float wash = smoothstep(edge - 0.14, edge + 0.14, mix(-0.19, 1.17, ink));
	vec3 ground = paper.rgb + 0.045 * (value - 0.5);
	COLOR = vec4(mix(ground, painted, wash), 1.0) * tint;
}
