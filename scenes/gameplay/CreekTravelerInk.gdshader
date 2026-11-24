shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D wash : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 local_pos;
varying vec3 normal_world;

void vertex() {
	local_pos = VERTEX;
	normal_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(normal_world);
	float key = dot(n, normalize(vec3(0.38, 0.84, -0.36)));
	float stroke = texture(wash, local_pos.xy * vec2(1.7, 0.72) + local_pos.z * vec2(0.8, -0.46)).g;
	float light = smoothstep(-0.34, 0.60, key + (stroke - 0.5)*0.22);
	vec3 ink = COLOR.rgb * mix(vec3(0.61, 0.62, 0.60), vec3(1.12, 1.12, 1.08), light);
	ALBEDO = ink * (0.80 + 0.42*stroke);
}
