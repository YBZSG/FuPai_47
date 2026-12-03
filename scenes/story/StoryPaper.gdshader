shader_type canvas_item;
render_mode unshaded;

float grain(vec2 point) {
	return fract(sin(dot(point, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float fiber = grain(floor(UV * vec2(1250.0, 270.0)));
	float grain_edge = grain(vec2(floor(UV.x * 190.0), 3.0));
	float edge = min(UV.y, 1.0 - UV.y) - grain_edge * 0.008;
	float margin = min(UV.x, 1.0 - UV.x);
	float coverage = smoothstep(0.0, 0.009, edge) * smoothstep(0.0, 0.003, margin);
	vec3 paper = mix(vec3(0.93, 0.888, 0.793), vec3(0.983, 0.956, 0.891), UV.x * 0.35 + 0.35);
	COLOR *= vec4(paper + (fiber - 0.5) * 0.025, coverage * 0.97);
}
