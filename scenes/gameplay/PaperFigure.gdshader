shader_type canvas_item;
render_mode unshaded;

uniform bool night = false;

void fragment() {
	vec4 paint = COLOR;
	vec2 dx = 1.15 * dFdx(UV);
	vec2 dy = 1.15 * dFdy(UV);
	float surrounding = min(
		min(texture(TEXTURE,UV+dx).a,texture(TEXTURE,UV-dx).a),
		min(texture(TEXTURE,UV+dy).a,texture(TEXTURE,UV-dy).a));
	float edge = (1.0-surrounding)*smoothstep(.17,.74,paint.a);
	vec3 ink = night ? vec3(.49,.58,.64) : vec3(.50,.56,.53);
	COLOR = vec4(paint.rgb*mix(vec3(1.0),ink,edge*.72),paint.a);
}
