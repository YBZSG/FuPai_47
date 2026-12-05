shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

uniform sampler2D scene_color : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, filter_linear, repeat_disable;
uniform vec4 architecture_ink : source_color = vec4(.31,.21,.16,1.);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
#include "CampaignArchitectureInk.gdshaderinc"
uniform sampler2D scene_geometry : hint_normal_roughness_texture, filter_nearest, repeat_disable;

bool is_architecture(vec4 geometry) {
	return abs(geometry.a-ARCHITECTURE_ROUGHNESS)<.006;
}

float architecture_joint(vec3 normal, vec2 uv, float depth_delta, float depth) {
	vec4 neighbour=texture(scene_geometry,uv);
	if (!is_architecture(neighbour)) {
		return 0.;
	}
	float fold=1.-dot(normal,normalize(neighbour.rgb*2.-1.));
	float continuous=1.-smoothstep(.045+depth*.003,.10+depth*.008,abs(depth_delta));
	return smoothstep(.38,.66,fold)*continuous;
}
#endif

vec4 view_at(vec2 uv, mat4 inverse_projection) {
	float depth=texture(scene_depth,uv).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		depth=depth*2.-1.;
	#endif
	return inverse_projection*vec4(uv*2.-1.,depth,1.);
}
float depth_at(vec2 uv,mat4 inverse_projection){
	vec4 p=view_at(uv,inverse_projection);
	return -p.z/p.w;
}
void vertex(){POSITION=vec4(VERTEX.xy,1.,1.);}
void fragment(){
	vec2 uv=SCREEN_UV;
	vec4 view=view_at(uv,INV_PROJECTION_MATRIX);
	float z=-view.z/view.w;
	vec3 position=(INV_VIEW_MATRIX*vec4(view.xyz/view.w,1.)).xyz;
	// Broad, world-anchored pressure variation; no animated grain or crawling noise.
	float pressure=.82+.18*sin(dot(position,vec3(.71,.39,.53)));
	float width=pressure*.90;
	#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		vec4 geometry=texture(scene_geometry,uv);
		float architecture_fade=1.-smoothstep(21.,69.,z);
		bool building=is_architecture(geometry) && architecture_fade>0.;
		if (building) {
			width=max(1.35,VIEWPORT_SIZE.y*(1.95/720.))*mix(.80,1.,pressure);
		}
	#endif
	vec2 px=width/VIEWPORT_SIZE;
	vec2 horizontal=vec2(px.x,0.);
	vec2 vertical=vec2(0.,px.y);
	float east=depth_at(uv+horizontal,INV_PROJECTION_MATRIX);
	float west=depth_at(uv-horizontal,INV_PROJECTION_MATRIX);
	float north=depth_at(uv+vertical,INV_PROJECTION_MATRIX);
	float south=depth_at(uv-vertical,INV_PROJECTION_MATRIX);
	// Opposing differences cancel the perspective slope of flat ground and walls.
	float crease=max(east+west-2.*z,north+south-2.*z);
	float edge=smoothstep(.012+z*.003,.04+z*.014,crease);
	float distance_fade=1.-smoothstep(10.,42.,z);
	vec3 color=texture(scene_color,uv).rgb;
	vec3 ink=mix(color*.42,vec3(.018,.026,.025),.30);
	ALBEDO=mix(color,ink,edge*distance_fade*.48);
	#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		if (building) {
			float profile=smoothstep(.020+z*.004,.065+z*.009,crease);
			vec3 normal=normalize(geometry.rgb*2.-1.);
			// One-sided samples keep the interior join lighter than the silhouette.
			float joint=max(architecture_joint(normal,uv+horizontal,east-z,z),
				architecture_joint(normal,uv+vertical,north-z,z));
			float stroke=max(profile*.88,joint*.36)*architecture_fade;
			vec3 pigment=min(color,mix(color*.24,architecture_ink.rgb,.60));
			ALBEDO=mix(color,pigment,stroke);
		}
	#endif
	ALPHA=1.;
}
