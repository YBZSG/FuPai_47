shader_type spatial;
uniform float light_blend = 0.;
render_mode cull_disabled, specular_disabled;
#include "CreekSideInk.gdshaderinc"
uniform sampler2D fissures : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform vec4 dry : source_color=vec4(.88,.87,.76,1);
uniform vec4 pool : source_color=vec4(.12,.16,.15,1);
uniform vec4 fog : source_color=vec4(.92,.90,.81,1);
uniform bool distant_ridge=false;
uniform sampler2D grove_floor : hint_default_black,repeat_disable,filter_linear;
uniform vec3 center;
uniform vec3 extent;
varying vec3 p;
varying vec3 face;
void vertex(){p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;face=normalize(MODEL_NORMAL_MATRIX*NORMAL);}
vec2 mirror_tile(vec2 uv){return 1.-abs(fract(uv*.5)*2.-1.);}
void fragment(){
	if(p.y<-.11){discard;}
	vec3 n=normalize(face);
	float side=abs(n.x)/(abs(n.x)+abs(n.z)+.0001);
	vec3 inside=clamp((p-center)/max(extent,vec3(.01))+.5,0.,1.);
	vec2 uv=mix(inside.xy,inside.zy,smoothstep(.20,.80,side))*vec2(.77,-.77)+vec2(.10,.86);
	vec2 top_uv=inside.xz*vec2(.71,.75)+vec2(.17,.11);
	if(distant_ridge){
		vec2 mountain=vec2(p.x*.013+p.z*.005,-p.y*.017+p.z*.001)+vec2(.30,.59);
		uv=mirror_tile(mountain+vec2(.025*sin(p.z*.09),.023*cos(p.x*.08)));
		top_uv=uv+vec2(.06,-.08);
	}
	vec3 front=texture(fissures,uv).rgb;
	vec3 top=texture(fissures,top_uv).rgb;
	vec3 pigment=mix(front,top,smoothstep(.60,.94,abs(n.y)));
	float value=dot(pigment,vec3(.25,.61,.14));
	float light=dot(n,normalize(vec3(-.54,.80,.30)));
	float mark=smoothstep(.05,.53,value);
	float ink=.17+.77*mark;
	ink*=.53+.47*smoothstep(-.25,.42,light);
	float plane=smoothstep(.65,.96,n.y);
	ink=mix(ink,.63+.26*mark,.48*plane);
	if(distant_ridge){
		ink=mix(.39+.46*smoothstep(-.33,.65,light),ink,.46);
		vec2 forest_uv=(vec2(p.x,-p.z)+vec2(48.,32.))/vec2(96.,168.);
		float roots=texture(grove_floor,forest_uv).r;
		ink*=1.-roots*(.46+.22*(1.-mark));
	}
	vec3 stone=mix(pool.rgb,dry.rgb,ink);
	stone=mix(stone,stone*vec3(.80,.88,.76),.42*plane);
	float dist=length(CAMERA_POSITION_WORLD-p);
	float air=1.-exp(-pow(max(0.,dist-14.)*(distant_ridge ? .014 : .010),1.48));
	float mist=.11*exp(-pow((p.y-2.2)/3.8,2.0))*smoothstep(19.,57.,dist);
	ALBEDO=bank_pigment(p,mix(stone,fog.rgb,clamp(air*.85+mist,0.,.94)),distant_ridge ? .72 : .45,CAMERA_POSITION_WORLD.z);
	EMISSION=ALBEDO*(1.-light_blend*.82);
	ALBEDO*=light_blend;
}
void light(){
	DIFFUSE_LIGHT+=ALBEDO*LIGHT_COLOR*ATTENUATION*(.28+.72*smoothstep(-.12,.30,dot(NORMAL,LIGHT)))/3.14159265;
}
