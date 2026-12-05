shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec4 ink = texture(TEXTURE, UV);
	float lightness = dot(ink.rgb, vec3(0.2126, 0.7152, 0.0722));
	float opacity = 1.0 - smoothstep(0.52, 0.75, lightness);
	COLOR = vec4(ink.rgb, ink.a * opacity);
}
