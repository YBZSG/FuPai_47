shader_type spatial;
render_mode unshaded,cull_disabled;
uniform sampler2D reflection : source_color,filter_linear,repeat_disable;
uniform bool painted_reflection=false;
uniform sampler2D bank_paint : source_color,filter_linear_mipmap,repeat_disable;
uniform sampler2D wash : source_color,filter_linear_mipmap,repeat_enable;
uniform float clock=0.;
uniform bool moonlit=false;
varying vec3 place;
void vertex(){place=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec2 p=place.xz;
	float wash_body=texture(wash,p*.035).r;
	float wave=sin(p.y*3.1+clock*.71+wash_body*2.)*.5+.5;
	float ripple=sin(p.y*7.2+clock*.93+sin(p.x*.46)*.7)*.5+.5;
	vec2 shift=vec2(.0012*(wave-.5),.0025*(ripple-.5));
	vec3 reflected_eye=reflect(-normalize(CAMERA_POSITION_WORLD-place),vec3(0.,1.,0.));
	vec3 mirror;
	if(painted_reflection){
		vec2 uv=vec2(.5+.46*dot(reflected_eye.xz,vec2(-.8,.6)),.56-.48*reflected_eye.y);
		mirror=texture(bank_paint,uv+shift).rgb;
	}else{
		mirror=texture(reflection,clamp(vec2(SCREEN_UV.x,1.-SCREEN_UV.y)+shift,vec2(.002),vec2(.998))).rgb;
	}
	vec3 dye=texture(wash,vec2(p.x*.024,p.y*.043+clock*.0018)).rgb;
	vec3 water=mix(vec3(.105,.235,.205),dye*.58,.35);
	float grazing=1.-abs(normalize(CAMERA_POSITION_WORLD-place).y);
	water=mix(water,mirror,.19+.17*grazing);
	// Short, broken washes leave quiet water between them. Their coordinates
	// stay on the river when the camera turns, rather than sliding on the screen.
	float broken=sin(p.x*2.4+sin(p.y*.63)*2.1)*.5+.5;
	float line=smoothstep(.78,.98,ripple)*smoothstep(.58,.85,broken)*smoothstep(.25,.60,wash_body);
	float distance_fade=1.-smoothstep(12.,70.,length(CAMERA_POSITION_WORLD-place));
	water=mix(water,vec3(.52,.58,.43),line*.12*distance_fade);
	float glint=pow(max(0.,dot(reflected_eye,normalize(vec3(-.62,.34,-.70)))),72.);
	water+=vec3(.38,.25,.10)*glint*(.25+.75*line);
	if(moonlit){
		water=mix(vec3(.033,.051,.093),mirror*vec3(.84,.85,1.00),.50+.23*grazing);
		water+=vec3(.22,.25,.33)*line*.22*distance_fade;
	}
	ALBEDO=water;
}
