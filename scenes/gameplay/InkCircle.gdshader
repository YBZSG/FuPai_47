shader_type canvas_item;
uniform vec4 pigment : source_color = vec4(0.63, 0.20, 0.15, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	vec4 brush = texture(TEXTURE, UV);
	vec2 p = UV - vec2(0.5);
	float angle = fract(atan(p.y, p.x) / TAU + 0.25);
	float written = 1.0 - smoothstep(progress - 0.008, progress + 0.008, angle);
	COLOR = vec4(pigment.rgb, brush.a * written * COLOR.a);
}
