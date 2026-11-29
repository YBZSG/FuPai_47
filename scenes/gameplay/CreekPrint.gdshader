shader_type canvas_item;
render_mode unshaded;

uniform float reveal : hint_range(0.0, 1.0) = 1.0;
uniform bool pigment_grade = false;
uniform bool night_grade = false;

varying vec4 brush_tint;

void vertex() { brush_tint = COLOR; }

void fragment() {
	vec4 paint = texture(TEXTURE, UV) * brush_tint;
	float paper_depth = (1.0-UV.x)*.69 + UV.y*.31;
	float edge_width = pigment_grade ? .095 : .21;
	float extent = edge_width + (pigment_grade ? .018 : 0.0);
	float front = mix(-extent, 1.0+extent, reveal);
	float opacity = 1.0 - smoothstep(front-edge_width, front+edge_width, paper_depth);

	// 保留纸白与青灰中间调，明暗取自画面本身。
	float value = dot(paint.rgb, vec3(.24,.61,.15));
	if (pigment_grade) {
		float light = smoothstep(.31,.78,value);
		vec3 shadow = night_grade ? vec3(.89,.996,1.065) : vec3(.91,1.032,1.007);
		vec3 highlight = night_grade ? vec3(1.025,1.019,.993) : vec3(1.025,1.016,.976);
		paint.rgb *= mix(shadow,highlight,light);
	} else {
		float paper = smoothstep(.45,.93,value);
		paint.rgb *= mix(vec3(.960,1.010,.988),vec3(1.009,1.005,.980),paper);
	}
	COLOR = vec4(paint.rgb, paint.a*opacity);
}
