shader_type spatial;
uniform float light_blend = 0.;
render_mode cull_disabled, specular_disabled;
#include "res://scenes/gameplay/InkFields.gdshaderinc"
#include "CreekSideInk.gdshaderinc"
#include "CreekPalette.gdshaderinc"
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
	// Wash out transitions with distance so the ridge has no hard light steps.
	vec2 bands = distant_ridge
		? vec2(smoothstep(-.64,.32,light), smoothstep(-.16,.89,light))
		: creek_ink_bands(light + .075*(mark-.5), .075);
	float split = dot(bands, vec2(.55, .45));
	vec3 stone;
	float dist=length(CAMERA_POSITION_WORLD-p);
	float air=creek_veil(dist,p.y);
	float mist = .76*air;
	if (distant_ridge) {
		// Closer slopes keep their mineral grain and cool ink. The yellow sky
		// wash reaches the summits behind them, leaving the bank readable below.
		float near_bank = 1. - smoothstep(32., 107., dist);
		float layer = smoothstep(42., 136., dist);
		vec2 slope_uv = vec2(p.z*.047+p.x*.029,-p.y*.066+.012*p.x);
		vec3 feldspar = mix(texture(fissures,mirror_tile(p.xz*.046)).rgb,
			texture(fissures,mirror_tile(slope_uv)).rgb, .28+.55*(1.-abs(n.y)));
		float strata = dot(feldspar,vec3(.24,.60,.16));
		float grain = smoothstep(.07,.64,strata);
		float crest = smoothstep(.27,.95,n.y);
		vec3 shale = mix(vec3(.075,.104,.092),vec3(.35,.405,.314),
			clamp(.10+.26*split+.38*grain+.10*crest+.12*mark,0.,1.));
		stone = mix(shale,vec3(.38,.42,.335),layer*.49);
		vec2 root_uv = (vec2(p.x,-p.z)+vec2(48.,32.))/vec2(96.,168.);
		stone *= 1. - texture(grove_floor,root_uv).r*.49*near_bank;
		mist = .035+.77*layer+.08*air;
	} else {
		float plane=smoothstep(.55,.90,n.y);
		float ink=(.11+.79*mark)*(.57+.43*split);
		ink=mix(ink,.32+.53*mark,.31*plane);
		stone=mix(pool.rgb,dry.rgb,ink)*(creek_ink_palette(bands)+vec3(.18));
		stone*=1.-(1.-smoothstep(.09,.35,value))*(.25+.16*plane);
	}
	vec3 graded=bank_pigment(p,mix(stone,fog.rgb,mist),distant_ridge ? .08 : .45,CAMERA_POSITION_WORLD.z);
	ALBEDO=dither_tpdf(graded,FRAGCOORD.xy);
	float sunlight = light_blend*(distant_ridge ? .53 : 1.);
	EMISSION=ALBEDO*(1.-sunlight*.82);
	ALBEDO*=sunlight;
}
void light(){
	DIFFUSE_LIGHT+=ALBEDO*LIGHT_COLOR*ATTENUATION*(.28+.72*smoothstep(-.12,.30,dot(NORMAL,LIGHT)))/3.14159265;
}
