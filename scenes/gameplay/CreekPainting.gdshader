shader_type canvas_item;
render_mode unshaded;
uniform float clock;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec2 uv = UV;
	float water = smoothstep(.595,.72,uv.y);
	uv.x += water*(.00095*sin(uv.y*66.-clock*1.7)+.00052*sin(uv.x*17.+uv.y*101.+clock));
	vec3 paint = texture(TEXTURE,uv).rgb;
	// Carry a little of the celadon water and cool ink of the modeled river into the silk.
	paint *= mix(vec3(.955,.978,.99),vec3(.905,1.005,1.028),water);
	COLOR = vec4(paint,tint.a);
}
