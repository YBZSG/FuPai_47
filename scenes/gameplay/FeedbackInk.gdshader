shader_type canvas_item;
uniform float written : hint_range(0.0,1.0) = 1.;
uniform vec2 cue = vec2(-2048.);
uniform float cue_radius = 0.;
uniform sampler2D brush_wash : source_color,filter_linear;
varying vec2 pen;
void vertex(){pen=VERTEX;}
void fragment(){
	vec2 paper=pen/300.;
	float wash=texture(brush_wash,clamp(vec2(.13+paper.x*.66,.11+paper.y*.77),0.,1.)).g;
	float edge=paper.y*.76+paper.x*.24+(wash-.32)*.071;
	float line=sin(pen.x*.39+pen.y*.135+wash*3.95);
	float feibai=smoothstep(.88,.99,line)*smoothstep(.47,.73,wash)*smoothstep(.46,.95,paper.x);
	COLOR.a*=(1.-smoothstep(written-.046,written+.025,edge))*(1.-.50*feibai);
	if(cue_radius>0.){COLOR.a*=mix(.035,1.,smoothstep(cue_radius,cue_radius+24.,distance(pen,cue)));}
}
