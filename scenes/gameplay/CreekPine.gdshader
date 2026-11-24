shader_type spatial;
render_mode unshaded,cull_disabled;
uniform sampler2D branches : source_color,filter_linear_mipmap,repeat_disable;
uniform vec4 mist : source_color=vec4(.88,.85,.74,1);
varying vec3 place;
void vertex(){place=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec4 tuft=texture(branches,UV);
	float dist=length(CAMERA_POSITION_WORLD-place);
	float air=clamp(1.-exp(-pow(dist*.012,1.50)),0.,.94);
	vec3 leaf=mix(tuft.rgb*.28,tuft.rgb*.94,smoothstep(.028,.26,tuft.g));
	ALBEDO=mix(leaf,mist.rgb,air*.78);
	ALPHA=tuft.a;
	ALPHA_SCISSOR_THRESHOLD=.29;
}
