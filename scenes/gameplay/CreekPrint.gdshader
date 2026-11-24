shader_type canvas_item;
render_mode unshaded;
uniform float reveal : hint_range(0.0, 1.0) = 1.0;

float grey(vec3 col) { return dot(col,vec3(.26,.61,.13)); }
void fragment() {
	vec2 step_uv = TEXTURE_PIXEL_SIZE * 1.26;
	vec3 c = texture(TEXTURE,UV).rgb;
	float l = grey(c);
	float near_min = min(min(grey(texture(TEXTURE,UV+vec2(step_uv.x,0.)).rgb),grey(texture(TEXTURE,UV-vec2(step_uv.x,0.)).rgb)),
		min(grey(texture(TEXTURE,UV+vec2(0.,step_uv.y)).rgb),grey(texture(TEXTURE,UV-vec2(0.,step_uv.y)).rgb)));
	float bleed = smoothstep(.018,.147,l-near_min);
	// The distant bank enters from the open sky, then the near bank passes under the runner.
	float paper_depth = (1.0-UV.x)*0.69 + UV.y*0.31;
	float front = mix(-0.21,1.21,reveal);
	float opacity = 1.0-smoothstep(front-.21,front+.21,paper_depth);
	COLOR = vec4(c*(1.-bleed*.24),opacity);
}
