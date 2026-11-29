shader_type spatial;
uniform float light_blend = 0.;
render_mode cull_disabled, specular_disabled;
#include "res://scenes/gameplay/InkFields.gdshaderinc"
#include "CreekSideInk.gdshaderinc"
uniform sampler2D fissures : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform vec4 dry : source_color=vec4(.82,.81,.73,1);
uniform vec4 pool : source_color=vec4(.16,.23,.22,1);
uniform vec4 fog : source_color=vec4(.92,.89,.81,1);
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
	float light=dot(n,CREEK_KEY);
	float mark=smoothstep(.04,.57,value);
	float split=.55*smoothstep(-.20,.12,light)+.45*smoothstep(.42,.76,light);
	float plane=smoothstep(.55,.90,n.y);
	float ink=(.11+.79*mark)*(.57+.43*split);
	ink=mix(ink,.32+.53*mark,.31*plane);
	if(distant_ridge){
		ink=mix(.32+.48*split,ink,.46);
		vec2 forest_uv=(vec2(p.x,-p.z)+vec2(48.,32.))/vec2(96.,168.);
		float roots=texture(grove_floor,forest_uv).r;
		ink*=1.-roots*(.46+.22*(1.-mark));
	}
	vec3 stone=mix(pool.rgb,dry.rgb,ink);
	vec3 bank_tone=mix(vec3(.63,.76,.79),vec3(1.08,1.00,.89),split);
	stone*=distant_ridge ? mix(bank_tone,vec3(1.),.42) : bank_tone;
	// Let broken mineral marks show on the rock, even in the broad lit plane.
	stone*=1.-(1.-smoothstep(.09,.35,value))*(.25+.16*plane);
	float dist=length(CAMERA_POSITION_WORLD-p);
	float air=creek_veil(dist,p.y);
	float mist=distant_ridge ? min(.88,.15+.98*air) : .76*air;
	vec3 graded=bank_pigment(p,mix(stone,fog.rgb,mist),distant_ridge ? .72 : .45,CAMERA_POSITION_WORLD.z);
	ALBEDO=dither_tpdf(graded,FRAGCOORD.xy);
	float sunlight=light_blend*(distant_ridge ? .63 : 1.);
	EMISSION=ALBEDO*(1.-sunlight*.82);
	ALBEDO*=sunlight;
}
void light(){
	DIFFUSE_LIGHT+=ALBEDO*LIGHT_COLOR*ATTENUATION*(.28+.72*smoothstep(-.12,.30,dot(NORMAL,LIGHT)))/3.14159265;
}
