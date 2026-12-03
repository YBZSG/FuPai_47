#include "res://scenes/gameplay/InkFields.gdshaderinc"
#include "res://scenes/gameplay/ClothLighting.gdshaderinc"
#include "CreekPalette.gdshaderinc"
#include "LanternWash.gdshaderinc"

uniform sampler2D wash : repeat_disable, filter_linear_mipmap;
uniform sampler2D figure_colors : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D face_mask : hint_default_black, repeat_disable, filter_linear_mipmap;
instance uniform bool ink_face_piece = false;
instance uniform bool ink_sewn_hands = false;
instance uniform bool stockade_ink = false;
instance uniform bool ink_cloth_piece = false;
instance uniform ivec4 ink_arm_binds = ivec4(-1);
uniform sampler2D cast_normals : hint_normal, repeat_disable, filter_linear_mipmap;
uniform float cast_relief = 0.;
uniform sampler2D cloth_ink_guide : repeat_disable, filter_linear_mipmap_anisotropic;
uniform bool atlas_cloth_mask = false;
#ifdef BRIDGE_FIGURE
uniform sampler2D fabric_normals : hint_normal, repeat_disable, filter_linear_mipmap;
uniform float relief_strength : hint_range(0.0,1.0) = .76;
instance uniform bool woven_piece = false;
#endif
uniform float hit = 0.0;
uniform float dissolve = 0.0;
uniform float page_opacity = 1.0;
uniform bool animated_cloth = false;
uniform sampler2D cloth_motion : filter_linear, repeat_disable;
#ifdef TAILORED_FIGURE
instance uniform float pattern_start = 0.;
instance uniform vec4 cloth_region = vec4(0.);
instance uniform vec4 forearm_rotation = vec4(0.,0.,0.,1.);
#endif
#ifdef MOUNTED_FIGURE
uniform sampler2D saddle_profile : filter_linear, repeat_disable;
uniform mat4 saddle_from_world;
#endif
uniform sampler2D cloth_cache : filter_nearest, repeat_disable;
uniform vec4 cloth_frames = vec4(0.);
uniform vec3 cloth_blend = vec3(0.);
uniform vec4 cloth_secondary_frames = vec4(0.);
uniform vec3 cloth_secondary_blend = vec3(0.);
uniform float cloth_secondary_weight = 0.0;
uniform vec3 cloth_dye = vec3(1.0);
uniform vec3 sun_direction = vec3(.38,.86,.26);
uniform vec4 lantern = vec4(0.);
uniform vec4 lantern_fill = vec4(0.);
uniform float cloth_trim_start = 1.0;
varying vec3 n_world;
varying vec3 ink_place;
varying vec3 world_place;
varying vec2 skin_weight;
#ifndef FIGURE_OUTLINE
varying float ink_coverage;
#endif
#ifdef TAILORED_FIGURE
varying vec3 cloth_rest_view;
#endif
vec3 cloth_sample(int vertex, float frame, int channel){
	return texelFetch(cloth_cache,ivec2(vertex,int(frame)*2+channel),0).xyz;
}
void vertex(){
	skin_weight = vec2(0.);
	if (ink_arm_binds.x >= 0) {
		ivec4 bones = ivec4(BONE_INDICES);
		vec4 wrists = vec4(equal(bones, ivec4(ink_arm_binds.x))) + vec4(equal(bones, ivec4(ink_arm_binds.y)));
		vec4 forearms = vec4(equal(bones, ivec4(ink_arm_binds.z))) + vec4(equal(bones, ivec4(ink_arm_binds.w)));
		skin_weight = vec2(dot(BONE_WEIGHTS, wrists), dot(BONE_WEIGHTS, forearms));
	}
#ifdef TAILORED_FIGURE
	cloth_rest_view=(MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;
	if(UV.x>3.95 && COLOR.a>.003){
		vec2 sample_uv=vec2(UV2.x,(pattern_start+UV2.y)/float(textureSize(cloth_motion,0).y));
		VERTEX+=transpose(MODEL_NORMAL_MATRIX)*(textureLod(cloth_motion,sample_uv,0.).xyz*COLOR.a);
	}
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
#ifdef MOUNTED_FIGURE
	// The coat cage resolves the moving saddle at its control points. Fine folds
	// between samples use the cross section of the same equipped horse.
	// Atlas rows 6 through 17 contain the two coat panels.
	if (UV.x>3.95 && UV2.y>=6. && UV2.y<18. && COLOR.a>.001) {
		vec3 p = (saddle_from_world*MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
		vec2 section = p.xy+vec2(0.,.10);
		float radial = length(section);
		float contact = smoothstep(-.06,.035,p.y)*smoothstep(-.53,-.48,p.z)*(1.-smoothstep(.44,.49,p.z));
		if (contact>0. && radial>.001 && radial<.65) {
			vec2 at = vec2(atan(section.x,section.y)/4.2+.5,(p.z+.53)/1.02);
			float boundary = min(.57, textureLod(saddle_profile,at,0.).r*.85);
			float push = .98*max(0.,boundary+.020-radial)*contact*smoothstep(.001,.035,COLOR.a);
			vec3 world_offset = transpose(mat3(saddle_from_world))*vec3(section*(push/radial),0.);
			VERTEX += transpose(MODEL_NORMAL_MATRIX)*world_offset;
		}
	}
#endif
	n_world=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	ink_place=VERTEX;
	world_place=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
#ifdef FIGURE_OUTLINE
	POSITION = figure_outline_clip(VERTEX,NORMAL,MODELVIEW_MATRIX,MODELVIEW_NORMAL_MATRIX,
		PROJECTION_MATRIX,VIEWPORT_SIZE,1.);
#endif
}
float figure_ink_silhouette(vec2 uv, float pigment) {
	if (ink_face_piece) return 1.;
	float wrist = smoothstep(.50, .62, skin_weight.x);
	if (uv.x>3.95) {
		float coverage = texture(face_mask,uv-vec2(4.,0.)).r;
		float silhouette = smoothstep(.30, .61, coverage);
		return max(max(silhouette, wrist), 1.-step(.1,pigment));
	}
	return ink_sewn_hands ? 1. : wrist;
}

void fragment(){
	if(page_opacity<1. && interleaved_gradient_noise(FRAGCOORD.xy)>=page_opacity)discard;
	if(dissolve>.0){
		float residue=texture(wash,fract(vec2(ink_place.x*.65+ink_place.y*.25,ink_place.z*.65+ink_place.y*.45))).r;
		if(dissolve>max(.001,residue))discard;
	}
#ifdef FIGURE_OUTLINE
	ALBEDO = outline_ink.rgb * (1.-figure_ink_silhouette(UV,COLOR.r));
	ALPHA = outline_ink.a;
#else
	vec3 nw=safe_normalize(n_world);
	vec3 smooth_normal=safe_normalize(NORMAL);
#ifdef TAILORED_FIGURE
	if(UV.x>3.95 || cloth_region.z>0.){
		NORMAL=cloth_fold_normal(smooth_normal,cloth_rest_view,VERTEX);
		nw=safe_normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	}
#endif
	float facing = abs(dot(safe_normalize(NORMAL),VIEW));
	bool fabric = ink_cloth_piece || animated_cloth;
	bool use_brush_wash = UV.x<=3.95;
#ifdef BRIDGE_FIGURE
	if (woven_piece) {
		// The dye atlas has independent UV islands. A second wash in that space
		// would paint a discontinuity across the cloth at every island boundary.
		use_brush_wash = false;
		vec2 xy = (texture(fabric_normals,UV).rg*2.-1.)*relief_strength;
		vec3 detail = vec3(xy,sqrt(max(.001,1.-dot(xy,xy))));
		NORMAL = safe_normalize(TANGENT*detail.x+BINORMAL*detail.y+NORMAL*detail.z);
		nw = safe_normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	}
#endif
	if (cast_relief>0. && UV.x>3.95) {
		vec2 relief=(texture(cast_normals,UV-vec2(4.,0.)).rg*2.-1.)*cast_relief;
		NORMAL=safe_normalize(TANGENT*relief.x+BINORMAL*relief.y+NORMAL*sqrt(max(.001,1.-dot(relief,relief))));
		nw=safe_normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	}
	float lit=dot(nw,normalize(sun_direction));
	vec3 base=COLOR.rgb;
	if (stockade_ink && OUTPUT_IS_SRGB && UV.x<=3.95) {
		// The grip uses linear glTF vertex dye. The compatibility renderer shades in sRGB.
		base=mix(12.92*base,1.055*pow(base,vec3(1./2.4))-.055,step(vec3(.0031308),base));
	}
#ifdef BRIDGE_FIGURE
	if (woven_piece) {
		base = texture(figure_colors,UV).rgb;
		// Compress the painted shadows. The fold changes value as it turns under the sun.
		float value = dot(base,vec3(.27,.56,.17));
		base *= mix(1.18,.91,smoothstep(.035,.52,value));
	}
#endif
	if(UV.x>3.95)base=texture(figure_colors,UV-vec2(4.,0.)).rgb;
	if(animated_cloth)base*=cloth_dye;
	if(animated_cloth && UV.y>cloth_trim_start)base=vec3(.477,.448,.319);
	vec3 paint=base;
	float brush = .5;
	if(use_brush_wash){
		brush=texture(wash,vec2(1.-abs(fract(UV.x)*2.-1.),UV.y)).r;
		paint*=1.-.10*(1.-smoothstep(.17,.49,brush))*step(.001,UV.y);
	}

	float contour = ink_calligraphic_contour(facing, lit, world_place);
	vec3 fill = ink_fill(OUTPUT_IS_SRGB);
	if (fabric && !ink_face_piece) {
		vec3 paper_light = mat3(VIEW_MATRIX)*cloth_paper_light(sun_direction);
		vec2 cloth_uv = UV.x>3.95 ? UV-vec2(4.,0.) : UV;
		vec3 guide = texture(cloth_ink_guide, cloth_uv).rgb;
		float cloth_weight = guide.b*(1.-smoothstep(.45, .86, skin_weight.x+skin_weight.y));
		if (atlas_cloth_mask) cloth_weight *= texture(face_mask,cloth_uv).a;
		// Keep the high-poly normal's fine relief in the light. Ink follows the large planes.
		vec3 paper_normal = safe_normalize(mix(smooth_normal, NORMAL, .20));
		float paper_facing = abs(dot(paper_normal, VIEW));
		float shade = dot(paper_normal, paper_light)-.12-.55*(guide.g-.5);
		vec2 bands = creek_ink_bands(shade, .063);
		float valley = smoothstep(.70, .90, guide.g);
		float bend = max(guide.r, valley*.60);
		float edge = cloth_brush_edge(paper_facing, bands.x, brush);
		vec3 form = cloth_ink_strokes(VERTEX, smooth_normal, paper_facing, paper_light);
		form *= vec3(.24*bend, .63, .23*bend);
		vec3 marks = cloth_paper_marks(shade, bend, guide.r, brush, edge, form);
		vec3 dye = OUTPUT_IS_SRGB ? paint : sqrt(paint);
		vec3 paper = cloth_tones(dye*vec3(.78,.81,.84), dye*1.015, dye*vec3(1.19,1.17,1.12), bands);
		paper *= 1. + .09*marks.y;
		paper = mix(paper, min(paper*.64,CLOTH_INK_COLOR), marks.x);
		paper = mix(paper, min(paper*.60,CLOTH_PEN_COLOR), marks.z);
		paint = mix(paint, OUTPUT_IS_SRGB ? paper : paper*paper, cloth_weight);
		vec3 paper_fill = creek_ink_palette(bands);
		fill = mix(fill, OUTPUT_IS_SRGB ? sqrt(paper_fill) : paper_fill, .66*cloth_weight);
	} else {
		paint *= mix(vec3(1.0), vec3(.39,.48,.46), contour * .86);
	}
	// Preserve ink silhouette legibility during hit flash while adding warm rim energy.
	vec3 hit_tint = mix(vec3(.96,.88,.66), vec3(.52,.36,.20), contour * .65);
	ink_coverage = figure_ink_silhouette(UV,COLOR.r);
	ALBEDO = mix(paint, hit_tint, clamp(hit, 0.0, 1.0)) * (1.-ink_coverage);
	EMISSION=ALBEDO*fill;
	if (lantern.w>0.) {
		vec3 tint = lantern_cloth_tint(world_place, nw, lantern, lantern_fill, OUTPUT_IS_SRGB);
		ALBEDO *= tint;
		EMISSION *= tint;
	}
	ROUGHNESS=1.;
#endif
}
#ifndef FIGURE_OUTLINE
void light(){
	// The direct key must also vanish inside the flat ink silhouette.
	if(LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT+=ink_key(NORMAL,LIGHT,LIGHT_COLOR,OUTPUT_IS_SRGB)*ATTENUATION*(1.-ink_coverage);
}
#endif
