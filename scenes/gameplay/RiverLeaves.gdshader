shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D branches : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 mist : source_color;
uniform vec2 atlas_range = vec2(0.0, 0.5);
uniform bool night = false;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wind = sin(TIME * 0.92 + dot(world_position.xz, vec2(0.24, 0.18)));
	VERTEX.x += 0.035 * wind * (1.0 - UV.y);
}

void fragment() {
	// On these cards v=0 is the hanging tip. In the painting it is the top.
	vec2 uv = vec2(atlas_range.x + clamp(UV.x, 0.001, 0.999) * atlas_range.y, 1.0 - UV.y);
	vec4 leaves = texture(branches, uv);
	vec3 ink = leaves.rgb * (night ? vec3(0.32, 0.44, 0.53) : vec3(0.73, 0.83, 0.75));
	float distance_to_eye = length(CAMERA_POSITION_WORLD - world_position);
	float air = 1.0 - exp(-max(0.0, distance_to_eye - 12.0) * 0.010);
	ALBEDO = mix(ink, mist.rgb, air * (night ? 0.40 : 0.65));
	ALPHA = leaves.a;
	ALPHA_SCISSOR_THRESHOLD = 0.37;
}
