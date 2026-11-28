shader_type canvas_item;
render_mode unshaded;
uniform float reveal : hint_range(0.0, 1.0) = 1.0;
uniform bool pigment_grade = false;
uniform bool night_grade = false;

varying vec4 brush_tint;
void vertex() { brush_tint=COLOR; }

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
	float edge_width = pigment_grade ? .095 : .21;
	if(pigment_grade)paper_depth+=.012*sin(UV.y*15.+UV.x*5.)+.005*sin(UV.y*38.-UV.x*9.);
	float extent = edge_width+(pigment_grade ? .018 : 0.);
	float front = mix(-extent,1.+extent,reveal);
	float opacity = 1.0-smoothstep(front-edge_width,front+edge_width,paper_depth);
	vec4 paint = texture(TEXTURE,UV)*brush_tint;
	vec3 body = paint.rgb*(1.-bleed*.22);
	float clear_paper = smoothstep(.45,.93,grey(body));
	// Keep the jade middle wash and warm unpainted whites in both the rendered
	// river and the hand-painted leaves that pass in front of it on the bank.
	body *= mix(vec3(.95,1.005,.98),vec3(1.,.991,.962),clear_paper);
	body = mix(body,vec3(.96,.934,.855),.085*clear_paper);
	if(pigment_grade){
		float value=grey(body);
		float lit=smoothstep(.32,.76,value);
		body=(body-.40)*1.10+.40;
		body*=mix(vec3(.91,1.005,1.035),night_grade ? vec3(1.015,1.02,1.025) : vec3(1.035,1.012,.95),lit);
		body=mix(vec3(grey(body)),body,1.06);
	}
	COLOR = vec4(body,paint.a*opacity);
}
