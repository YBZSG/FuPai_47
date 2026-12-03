shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform bool sackcloth = false;
uniform sampler2D strata : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mottle : source_color, filter_linear_mipmap, repeat_enable;

varying vec3 place;
varying vec3 world_normal;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 normal = normalize(world_normal);
	vec3 pigment;
	if (sackcloth) {
		vec2 threads = UV * vec2(70.0, 41.0);
		vec2 visible = 1.0 - smoothstep(vec2(0.22), vec2(0.57), fwidth(threads));
		vec2 yarn = cos(6.28318 * threads) * visible;
		float weave = 0.044 * yarn.x + 0.034 * yarn.y;
		float stain = texture(mottle, UV * vec2(1.35, 0.72)).r;
		float band = 1.0 - smoothstep(0.006, 0.025, abs(UV.y - 0.36));
		band += 0.65 * (1.0 - smoothstep(0.003, 0.013, abs(UV.y - 0.413)));
		float panel_seam = 1.0 - smoothstep(0.001, 0.010, abs(fract(UV.x * 2.0 + 0.28) - 0.5));
		pigment = mix(vec3(0.158,0.134,0.106), COLOR.rgb, 0.41);
		pigment *= (0.89 + weave + 0.22 * sqrt(stain)) * (1.0 - 0.17 * panel_seam);
		pigment = mix(pigment, vec3(0.063,0.082,0.070), band * 0.42);
	} else {
		vec3 blend = pow(abs(normal), vec3(3.0));
		blend /= max(dot(blend,vec3(1.0)),0.0001);
		float bed = texture(strata,place.zy * vec2(0.31,-0.38)).r * blend.x
			+ texture(strata,place.xz * vec2(0.34,0.30)).r * blend.y
			+ texture(strata,place.xy * vec2(0.32,-0.38)).r * blend.z;
		float grit = texture(mottle,place.xz * 0.31 + place.y * vec2(0.08,0.17)).r;
		float value = smoothstep(0.057,0.49,bed);
		pigment = mix(vec3(0.137,0.143,0.129),vec3(0.254,0.258,0.224),value);
		float lichen = smoothstep(0.60,0.91,normal.y) * smoothstep(0.12,0.51,grit);
		pigment = mix(pigment,vec3(0.223,0.232,0.183),lichen * 0.23);
		pigment *= 0.83 + 0.24 * dot(COLOR.rgb,vec3(0.27,0.56,0.17)) + 0.13 * grit;
	}
	ALBEDO = pigment;
	EMISSION = pigment * 0.20;
	ROUGHNESS = 0.97;
}

void light() {
	float diffuse = smoothstep(-0.27,0.60,dot(NORMAL,LIGHT));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.29 + 0.71 * diffuse) / 3.14159;
}
