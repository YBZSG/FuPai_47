shader_type canvas_item;
render_mode unshaded;
varying float blend;
void vertex(){blend=COLOR.a;}
float grey(vec3 col) {return dot(col,vec3(.26,.61,.13));}
void fragment(){
	vec2 step_uv=TEXTURE_PIXEL_SIZE*1.26;
	vec3 c=texture(TEXTURE,UV).rgb;
	float l=grey(c);
	float near_min=min(min(grey(texture(TEXTURE,UV+vec2(step_uv.x,0.)).rgb),grey(texture(TEXTURE,UV-vec2(step_uv.x,0.)).rgb)),
		min(grey(texture(TEXTURE,UV+vec2(0.,step_uv.y)).rgb),grey(texture(TEXTURE,UV-vec2(0.,step_uv.y)).rgb)));
	float bleed=smoothstep(.018,.147,l-near_min);
	vec3 print_color=c*(1.-bleed*.24);
	COLOR=vec4(print_color,blend);
}
