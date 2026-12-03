shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec2 edge = abs(2.0 * UV - 1.0);
	float ink = smoothstep(.87, 1.29, length(edge * vec2(.82,.93)));
	COLOR = vec4(.29,.047,.037,ink*(.41+.045*sin(TIME*3.2)));
}
