shader_type spatial;
render_mode unshaded,cull_disabled;

uniform float clock=0.0;
uniform vec4 paper : source_color=vec4(.89,.90,.83,1.0);
uniform vec4 mineral : source_color=vec4(.48,.67,.64,1.0);

void fragment() {
	float u=UV.x;
	float v=UV.y;
	float edge=smoothstep(.0,.14,u)*(1.0-smoothstep(.86,1.0,u));
	float phase=v*7.0-clock*1.46;
	float phase2=v*11.5-clock*2.18;
	float curtain=1.0-smoothstep(.11,.39,abs(u-.48+.025*sin(phase)+.011*sin(phase2)));
	float sheet=1.0-smoothstep(.03,.14,abs(u-.33-.022*sin(phase*1.31)));
	float streak=1.0-smoothstep(.02,.09,abs(u-.64+.018*cos(phase2*.87)));
	float splash_mist=smoothstep(.72,1.0,v)*(.65+.35*sin(u*14.0-clock*2.7));
	float light=clamp(.46+.36*curtain+.09*sheet+.06*streak+.18*splash_mist,0.0,1.0);
	ALBEDO=mix(mineral.rgb,paper.rgb,light);
	ALPHA=edge*clamp(.31+.42*curtain+.12*sheet+.07*streak+.16*splash_mist,0.0,0.96);
}
