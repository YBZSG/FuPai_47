shader_type canvas_item;
render_mode unshaded;

void fragment() {
	float grain = fract(sin(dot(floor(UV * vec2(130.0, 17.0)), vec2(12.9898, 78.233))) * 43758.5453);
	float edge = 1.0 - abs(UV.y * 2.0 - 1.0);
	COLOR.a *= smoothstep(0.03, 0.38, edge + grain * 0.18) * smoothstep(0.0, 0.12, UV.x) * smoothstep(0.0, 0.18, 1.0 - UV.x);
}
