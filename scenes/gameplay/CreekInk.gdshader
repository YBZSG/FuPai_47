shader_type spatial;
uniform float light_blend = 0.;
render_mode cull_disabled, specular_disabled;
#include "CreekSideInk.gdshaderinc"
uniform bool figure = false;
uniform bool old_wood = false;
uniform vec4 mist : source_color = vec4(.88,.85,.74,1.);
uniform vec3 foot = vec3(0.0,0.0,500.0);
uniform sampler2D pigment : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 place;
varying vec3 face;
void vertex() {
	place=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	face=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
	if(!figure && place.y < -.12) { discard; }
	vec3 n=normalize(face);
	float key=dot(n,normalize(vec3(-.42,.79,-.40)));
	float bloom=texture(pigment,vec2(place.x*.038+place.z*.017,place.y*.043-place.z*.011)).g;
	float band=smoothstep(-.12,.06,key+.10*(bloom-.5));
	float light=smoothstep(.54,.64,key);
	vec3 base=COLOR.rgb;
	vec3 ink=base*mix(vec3(.43,.49,.48),vec3(.99,1.,.95),band);
	ink*=.94+.09*light;
	float grain=figure ? .12 : .63;
	ink*=1.+grain*(bloom-.54);
	if (!figure) {
		float slope=1.-abs(n.y);
		float stone_line=place.y*.65+sin(place.z*.32+place.x*.15)*.61+1.9*bloom;
		float ledge=smoothstep(.57,.78,fract(stone_line))*(1.-smoothstep(.82,.98,fract(stone_line)));
		ink*=1.-.34*ledge*smoothstep(.12,.65,slope);
		float distant=length(CAMERA_POSITION_WORLD-place);
		float air=1.-exp(-pow(max(0.,distant-14.)*.0106,1.32));
		float shade=(1.-smoothstep(.18,.82,length((place.xz-foot.xz)*vec2(1.,1.45))))*exp(-max(foot.y-place.y,0.)*1.7);
		ink*=1.-.29*shade;
		if(old_wood){
			float bark=texture(pigment,vec2(.49*place.x+.29*place.z+.10*place.y,-.105*place.y)).g;
			ink=mix(ink*.40,ink*2.05,smoothstep(.07,.58,bark)*(.44+.52*light));
		}
		ink=mix(ink,mist.rgb,clamp(air*.91,0.,.93));
	} else {
		float edge=abs(dot(normalize(CAMERA_POSITION_WORLD-place),n));
		ink*=mix(.74,1.,smoothstep(.025,.21,edge));
	}
	ALBEDO=bank_pigment(place,ink,old_wood ? .28 : .48,CAMERA_POSITION_WORLD.z);
	EMISSION=ALBEDO*(1.-light_blend*.82);
	ALBEDO*=light_blend;
}
void light(){
	DIFFUSE_LIGHT+=ALBEDO*LIGHT_COLOR*ATTENUATION*(.28+.72*smoothstep(-.12,.30,dot(NORMAL,LIGHT)))/3.14159265;
}
