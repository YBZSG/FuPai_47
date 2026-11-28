shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float clock;
uniform bool night;
uniform vec4 interior_plane;
varying vec3 place;
varying vec3 direction;
void vertex(){
	vec3 root=MODEL_MATRIX[3].xyz;
	float phase=dot(root.xz,vec2(.13,.18))+clock*1.8;
	float wind=pow(UV.x,1.4)*(.075*sin(phase-VERTEX.x*2.)+.025*sin(phase*1.64-VERTEX.y*3.));
	VERTEX.z+=wind;
	VERTEX.y+=wind*.18;
	place=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	direction=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	if(dot(interior_plane.xyz,place)>interior_plane.w)discard;
	float fold=smoothstep(-.32,.47,dot(normalize(direction),normalize(vec3(.46,.79,.39))));
	vec3 dye=COLOR.rgb*mix(vec3(.57,.67,.68),vec3(1.10,1.025,.90),fold);
	if(night)dye*=vec3(.37,.49,.62);
	ALBEDO=dye;
}
