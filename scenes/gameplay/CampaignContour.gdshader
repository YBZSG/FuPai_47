shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

uniform sampler2D scene_color : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, filter_linear, repeat_disable;

float depth_at(vec2 uv,mat4 inverse_projection){
	vec4 p=inverse_projection*vec4(uv*2.-1.,texture(scene_depth,uv).r,1.);
	return -p.z/p.w;
}
void vertex(){POSITION=vec4(VERTEX.xy,1.,1.);}
void fragment(){
	vec2 uv=SCREEN_UV;
	float z=depth_at(uv,INV_PROJECTION_MATRIX);
	vec4 view=INV_PROJECTION_MATRIX*vec4(uv*2.-1.,texture(scene_depth,uv).r,1.);
	vec3 position=(INV_VIEW_MATRIX*vec4(view.xyz/view.w,1.)).xyz;
	// Broad, world-anchored pressure variation; no animated grain or crawling noise.
	float pressure=.82+.18*sin(dot(position,vec3(.71,.39,.53)));
	vec2 px=pressure*.90/VIEWPORT_SIZE;
	float east=depth_at(clamp(uv+vec2(px.x,0.),vec2(0.),vec2(1.)),INV_PROJECTION_MATRIX);
	float west=depth_at(clamp(uv-vec2(px.x,0.),vec2(0.),vec2(1.)),INV_PROJECTION_MATRIX);
	float north=depth_at(clamp(uv+vec2(0.,px.y),vec2(0.),vec2(1.)),INV_PROJECTION_MATRIX);
	float south=depth_at(clamp(uv-vec2(0.,px.y),vec2(0.),vec2(1.)),INV_PROJECTION_MATRIX);
	// Opposing differences cancel the perspective slope of flat ground and walls.
	float crease=max(east+west-2.*z,north+south-2.*z);
	float edge=smoothstep(.012+z*.003,.04+z*.014,crease);
	float distance_fade=1.-smoothstep(10.,42.,z);
	vec3 color=texture(scene_color,uv).rgb;
	vec3 ink=mix(color*.42,vec3(.018,.026,.025),.30);
	ALBEDO=mix(color,ink,edge*distance_fade*.48);
	ALPHA=1.;
}
