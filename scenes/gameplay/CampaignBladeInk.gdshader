shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

global uniform float fever_blend;
uniform sampler2D brush : filter_linear_mipmap, repeat_disable;

void fragment(){
	float coverage=texture(brush,vec2(.04+.94*(1.-UV.x),.20+.70*UV.y)).a;
	float dry=smoothstep(.31,.94,UV.x);
	float fibers=.5+.5*sin(UV.y*51.+.46*sin(UV.x*23.+UV.y*13.));
	coverage *= 1.-dry*.56*smoothstep(.19,.83,fibers);
	float light=smoothstep(.24,.76,dot(COLOR.rgb,vec3(.24,.61,.15)));
	vec3 gold=COLOR.rgb*vec3(1.07,.81,.47);
	ALBEDO=mix(COLOR.rgb,gold,light*fever_blend*.80);
	ALPHA=COLOR.a*coverage;
}
