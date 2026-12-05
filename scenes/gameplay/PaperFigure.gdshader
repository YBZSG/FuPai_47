shader_type canvas_item;
render_mode unshaded;

uniform bool night = false;
uniform bool moonlit_cloth = false;
varying vec4 brush_tint;

void vertex() {
	brush_tint = COLOR;
}

void fragment() {
	vec4 pigment = texture(TEXTURE, UV);
	if (moonlit_cloth) {
		float warmth = pigment.r - pigment.b;
		float red = pigment.r - pigment.g;
		float cinnabar = smoothstep(.09,.19,red)*smoothstep(.73,.85,red/max(.001,warmth));
		float value = dot(pigment.rgb,vec3(.25,.60,.15));
		vec3 gray_cloth = value*vec3(.92,.95,.98);
		pigment.rgb = mix(pigment.rgb,gray_cloth,smoothstep(.022,.115,warmth)*(1.-cinnabar));
	}
	vec4 paint = pigment * brush_tint;
	vec2 dx = 1.35 * dFdx(UV);
	vec2 dy = 1.35 * dFdy(UV);
	float surrounding = min(
		min(texture(TEXTURE,UV+dx).a,texture(TEXTURE,UV-dx).a),
		min(texture(TEXTURE,UV+dy).a,texture(TEXTURE,UV-dy).a));
	float edge = (1.0-surrounding)*smoothstep(.17,.74,paint.a);
	vec3 ink = night ? vec3(.107,.111,.130) : vec3(.106,.078,.060);
	COLOR = vec4(mix(paint.rgb,min(paint.rgb,ink),edge*.69),paint.a);
}
