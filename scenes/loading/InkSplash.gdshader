shader_type canvas_item;
render_mode unshaded;

varying vec4 pigment;

void vertex() {
	pigment = COLOR;
}

void fragment() {
	float darkness = 1.0 - texture(TEXTURE, UV).r;
	float ink = smoothstep(0.03, 0.88, darkness);
	COLOR = vec4(pigment.rgb, pigment.a * ink);
}
