shader_type canvas_item;
// 只牵动山雾的淡墨，树干、地平线和题字保持稳定。
uniform float breath = 0.;
void fragment(){
	vec4 source=texture(TEXTURE,UV);
	float mist=smoothstep(.40,.80,dot(source.rgb,vec3(.21,.65,.14)));
	vec2 wind=vec2(.00165*sin(breath*.39+UV.y*6.),.00095*sin(breath*.31+UV.x*5.));
	vec2 interior=smoothstep(vec2(.0),vec2(.025),UV)*smoothstep(vec2(.0),vec2(.025),1.-UV);
	COLOR=texture(TEXTURE,UV+wind*interior*mist);
}
