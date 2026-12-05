shader_type canvas_item;
// 只牵动山雾的淡墨，树干、地平线和题字保持稳定。
uniform float breath = 0.;
uniform vec4 paper_color : source_color;
void fragment(){
	vec4 source=texture(TEXTURE,UV);
	float mist=smoothstep(.40,.80,dot(source.rgb,vec3(.21,.65,.14)));
	// Layered incommensurate frequencies keep mountain mist organic and non-looping.
	vec2 wind=vec2(
		.00145*sin(breath*.39+UV.y*6.)+.00055*sin(breath*.23-UV.y*9.4+1.3),
		.00080*sin(breath*.31+UV.x*5.)+.00032*cos(breath*.19+UV.x*8.1)
	);
	vec2 interior=smoothstep(vec2(.0),vec2(.025),UV)*smoothstep(vec2(.0),vec2(.025),1.-UV);
	vec3 paper_ink = texture(TEXTURE, UV + wind * interior * mist).rgb;
	float grey = dot(paper_ink, vec3(0.2126, 0.7152, 0.0722));
	float strength = mix(0.13, 0.34, smoothstep(0.30, 1.0, UV.x));
	vec3 ink_on_paper = grey * vec3(1.012, 1.0, 0.982);
	COLOR = vec4(mix(paper_color.rgb, ink_on_paper, strength), 1.0);
}
