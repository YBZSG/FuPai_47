#include "res://scenes/gameplay/InkFields.gdshaderinc"

uniform sampler2D wash : repeat_disable, filter_linear_mipmap;
uniform float hit = 0.0;
uniform float dissolve = 0.0;
uniform float page_opacity = 1.0;
uniform bool animated_cloth = false;
uniform sampler2D cloth_motion : filter_linear, repeat_disable;
#ifdef TAILORED_FIGURE
instance uniform vec4 cloth_region = vec4(0.);
instance uniform vec4 forearm_rotation = vec4(0.,0.,0.,1.);
#endif
uniform sampler2D cloth_cache : filter_nearest, repeat_disable;
uniform vec4 cloth_frames = vec4(0.);
uniform vec3 cloth_blend = vec3(0.);
uniform vec4 cloth_secondary_frames = vec4(0.);
uniform vec3 cloth_secondary_blend = vec3(0.);
uniform float cloth_secondary_weight = 0.0;
uniform vec3 cloth_dye = vec3(1.0);
uniform vec4 lantern = vec4(0.);
uniform float cloth_trim_start = 1.0;
varying vec3 n_world;
varying vec3 ink_place;
varying vec3 world_place;
vec3 cloth_sample(int vertex, float frame, int channel){
	return texelFetch(cloth_cache,ivec2(vertex,int(frame)*2+channel),0).xyz;
}
void vertex(){
#ifdef TAILORED_FIGURE
	if(dot(forearm_rotation.xyz,forearm_rotation.xyz)>.000001){
		vec4 r=forearm_rotation.w<0.?-forearm_rotation:forearm_rotation;
		vec4 q=normalize(mix(vec4(0.,0.,0.,1.),r,smoothstep(.002,.045,VERTEX.y)));
		VERTEX+=2.*cross(q.xyz,cross(q.xyz,VERTEX)+q.w*VERTEX);
		NORMAL+=2.*cross(q.xyz,cross(q.xyz,NORMAL)+q.w*NORMAL);
	}
	if(cloth_region.z>0.){
		vec3 offset=textureLod(cloth_motion,cloth_region.xy+UV2*cloth_region.zw,0.).xyz;
		VERTEX+=transpose(MODEL_NORMAL_MATRIX)*offset;
	}
#endif
	if(animated_cloth){
		vec3 a=mix(cloth_sample(VERTEX_ID,cloth_frames.x,0),cloth_sample(VERTEX_ID,cloth_frames.y,0),cloth_blend.x);
		vec3 b=mix(cloth_sample(VERTEX_ID,cloth_frames.z,0),cloth_sample(VERTEX_ID,cloth_frames.w,0),cloth_blend.y);
		VERTEX=mix(a,b,cloth_blend.z);
		vec3 na=mix(cloth_sample(VERTEX_ID,cloth_frames.x,1),cloth_sample(VERTEX_ID,cloth_frames.y,1),cloth_blend.x);
		vec3 nb=mix(cloth_sample(VERTEX_ID,cloth_frames.z,1),cloth_sample(VERTEX_ID,cloth_frames.w,1),cloth_blend.y);
		NORMAL=normalize(mix(na,nb,cloth_blend.z));
		if(cloth_secondary_weight>0.){
			vec3 c=mix(cloth_sample(VERTEX_ID,cloth_secondary_frames.x,0),cloth_sample(VERTEX_ID,cloth_secondary_frames.y,0),cloth_secondary_blend.x);
			vec3 d=mix(cloth_sample(VERTEX_ID,cloth_secondary_frames.z,0),cloth_sample(VERTEX_ID,cloth_secondary_frames.w,0),cloth_secondary_blend.y);
			vec3 nc=mix(cloth_sample(VERTEX_ID,cloth_secondary_frames.x,1),cloth_sample(VERTEX_ID,cloth_secondary_frames.y,1),cloth_secondary_blend.x);
			vec3 nd=mix(cloth_sample(VERTEX_ID,cloth_secondary_frames.z,1),cloth_sample(VERTEX_ID,cloth_secondary_frames.w,1),cloth_secondary_blend.y);
			VERTEX=mix(VERTEX,mix(c,d,cloth_secondary_blend.z),cloth_secondary_weight);
			NORMAL=normalize(mix(NORMAL,mix(nc,nd,cloth_secondary_blend.z),cloth_secondary_weight));
		}
	}
	n_world=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	ink_place=VERTEX;
	world_place=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	if(page_opacity<1. && fract(52.9829189*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))))>=page_opacity)discard;
	if(dissolve>.0){
		float residue=texture(wash,fract(vec2(ink_place.x*.65+ink_place.y*.25,ink_place.z*.65+ink_place.y*.45))).r;
		if(dissolve>max(.001,residue))discard;
	}
	float cloth=step(.001,UV.y);
	float brush=texture(wash,vec2(1.-abs(fract(UV.x)*2.-1.),UV.y)).r;
	float pooled=1.-smoothstep(.17,.49,brush);
	float lit=dot(normalize(n_world),normalize(vec3(.38,.86,.26)));
	vec3 base=COLOR.rgb;
	if(animated_cloth)base*=cloth_dye;
	if(animated_cloth && UV.y>cloth_trim_start)base=vec3(.477,.448,.319);
	// Two designed paint planes, with only pixel-sized softening of their boundary.
	float aa=max(.018,fwidth(lit)*1.15);
	float shade=smoothstep(.13-aa,.13+aa,lit);
	vec3 tone=mix(vec3(.37,.48,.49),vec3(1.12,1.10,.98),shade);
	vec3 paint=base*tone*(1.-.10*pooled*cloth);

	if(lantern.w>0.){
		vec3 delta=lantern.xyz-world_place;
		float falloff=1.-smoothstep(.35,lantern.w*1.35,length(delta));
		float facing=dot(normalize(n_world),normalize(delta));
		float lamplight=smoothstep(.05,.38,facing)*falloff;
		paint+=lamplight*(base*vec3(.46,.23,.05)+vec3(.038,.017,.003));
	}
	float facing = abs(dot(normalize(NORMAL),VIEW));
	paint *= mix(vec3(1.0),vec3(.39,.48,.46),ink_contour(facing)*.83);
	ALBEDO=mix(paint,vec3(.94,.86,.65),hit);
	ROUGHNESS=1.;
}
