shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D wash : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float light_blend = 0.;
uniform bool mineral = false;
uniform vec4 mist : source_color = vec4(.88,.86,.77,1.);
varying vec3 place;
varying vec3 face;

void vertex() {
	place=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	face=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
	vec3 n=normalize(face);
	vec3 weights=pow(abs(n),vec3(4.));
	weights/=weights.x+weights.y+weights.z;
	float pigment=texture(wash,place.xy*.42).g*weights.z
		+texture(wash,place.zy*.42).g*weights.x
		+texture(wash,place.xz*.42).g*weights.y;
	float lit=smoothstep(-.15,.25,dot(n,normalize(vec3(-.54,.80,.30))));
	vec3 color=COLOR.rgb*mix(vec3(.53,.64,.64),vec3(1.12,1.08,.95),lit);
	if(mineral) {
		float deposit=smoothstep(.055,.53,pigment);
		vec3 stone=mix(vec3(.029,.043,.036),vec3(.59,.58,.46),deposit);
		color=mix(color*1.22,stone,.48)*mix(.73,1.,lit);
	}
	float edge=1.-smoothstep(.025,.11,abs(dot(normalize(NORMAL),VIEW)));
	color*=1.-edge*.16;
	float distance=length(CAMERA_POSITION_WORLD-place);
	float air=1.-exp(-pow(max(0.,distance-14.)*.0106,1.32));
	ALBEDO=mix(color,mist.rgb,air*.85);
	EMISSION=ALBEDO*(1.-light_blend*.82);
	ALBEDO*=light_blend;
}
void light() {
	DIFFUSE_LIGHT+=ALBEDO*LIGHT_COLOR*ATTENUATION*(.28+.72*smoothstep(-.12,.30,dot(NORMAL,LIGHT)))/3.14159265;
}
