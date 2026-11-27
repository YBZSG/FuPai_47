shader_type spatial;
uniform float light_blend = 0.;
render_mode cull_disabled, specular_disabled;
uniform sampler2D painted : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform vec3 bounds[25];
uniform vec3 foot;
uniform bool bank = false;
uniform vec4 mist : source_color=vec4(.87,.85,.74,1);
varying vec3 stone;
varying vec3 place;
varying vec3 normal3;
void vertex() {
	stone=VERTEX;
	place=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	normal3=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	float x=clamp(.5+stone.x*.41,0.,1.)*24.;
	vec3 stripe=mix(bounds[int(floor(x))],bounds[int(ceil(x))],fract(x));
	float band=clamp(.28+stone.z*.26-stone.y*1.95,.02,.98);
	vec3 wash=texture(painted,bank ? UV : vec2(stripe.x,mix(stripe.y,stripe.z,band))).rgb;
	float lit=smoothstep(-.11,.09,dot(normalize(normal3),normalize(vec3(-.5,.87,-.39))));
	vec3 ink=wash*mix(.73,1.09,lit)*mix(vec3(.87,.93,.86),vec3(.98,1.,.95),band);
	float shadow=(1.-smoothstep(.14,.78,length((place.xz-foot.xz)*vec2(1.,1.35))))*exp(-max(foot.y-place.y,0.)*1.8);
	ink*=1.-.36*shadow;
	float air=1.-exp(-pow(max(0.,length(CAMERA_POSITION_WORLD-place)-14.)*.008,1.4));
	ALBEDO=mix(ink,mist.rgb,air*.88);
	EMISSION=ALBEDO*(1.-light_blend*.82);
	ALBEDO*=light_blend;
}
void light(){
	DIFFUSE_LIGHT+=ALBEDO*LIGHT_COLOR*ATTENUATION*(.28+.72*smoothstep(-.12,.30,dot(NORMAL,LIGHT)))/3.14159265;
}
