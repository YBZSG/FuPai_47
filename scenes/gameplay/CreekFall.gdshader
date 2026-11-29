shader_type spatial;
render_mode unshaded,cull_disabled;

uniform float clock=0.0;
uniform vec4 paper : source_color=vec4(.96,.95,.86,1.0);
uniform vec4 mineral : source_color=vec4(.48,.67,.64,1.0);

void fragment() {
	float u=UV.x;
	float v=UV.y;
	float edge=smoothstep(.0,.14,u)*(1.0-smoothstep(.86,1.0,u));
	float phase=v*7.0-clock*1.46;
	float curtain=1.0-smoothstep(.11,.39,abs(u-.48+.025*sin(phase)));
	float sheet=1.0-smoothstep(.03,.14,abs(u-.33-.022*sin(phase*1.31)));
	float light=.48+.38*curtain+.09*sheet;
	ALBEDO=mix(mineral.rgb,paper.rgb,light);
	ALPHA=edge*(.33+.43*curtain+.13*sheet);
}
