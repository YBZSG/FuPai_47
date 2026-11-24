shader_type spatial;
render_mode unshaded,cull_disabled;
uniform float clock=0.;
uniform vec4 paper : source_color=vec4(.96,.95,.86,1.);
uniform vec4 mineral : source_color=vec4(.48,.67,.64,1.);
void fragment(){
	float u=UV.x;
	float v=UV.y;
	float drift=.06*sin(v*15.-clock*1.25)+.025*sin(v*33.+clock);
	float line=sin((u+drift)*25.+1.6*sin(v*5.-clock));
	float edge=smoothstep(.0,.14,u)*(1.-smoothstep(.86,1.,u));
	float dry=smoothstep(-.73,.32,line);
	ALBEDO=mix(mineral.rgb,paper.rgb,.60+.39*dry);
	ALPHA=edge*(.29+.63*dry);
}
