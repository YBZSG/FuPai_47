shader_type canvas_item;
render_mode unshaded;

uniform bool night = false;

void fragment() {
	vec4 paint = COLOR;
	vec2 dx = 1.35 * dFdx(UV);
	vec2 dy = 1.35 * dFdy(UV);
	float surrounding = min(
		min(texture(TEXTURE,UV+dx).a,texture(TEXTURE,UV-dx).a),
		min(texture(TEXTURE,UV+dy).a,texture(TEXTURE,UV-dy).a));
	float edge = (1.0-surrounding)*smoothstep(.17,.74,paint.a);
	vec3 ink = night ? vec3(.107,.111,.130) : vec3(.106,.078,.060);
	COLOR = vec4(mix(paint.rgb,min(paint.rgb,ink),edge*.69),paint.a);
}
