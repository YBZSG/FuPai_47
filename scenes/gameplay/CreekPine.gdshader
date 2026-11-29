shader_type spatial;
render_mode unshaded,cull_disabled;
#include "CreekSideInk.gdshaderinc"
uniform sampler2D branches : source_color,filter_linear_mipmap,repeat_disable;
uniform vec4 mist : source_color=vec4(.88,.85,.74,1);
uniform vec3 leaf_tint=vec3(1.);
uniform bool interior_camera=false;
uniform bool painted_clusters=false;
uniform vec4 interior_plane=vec4(0.);
varying vec3 place;
void vertex(){place=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	if(interior_camera && dot(place,interior_plane.xyz)>interior_plane.w)discard;
	vec4 tuft=texture(branches,UV);
	if(painted_clusters)tuft=texture(branches,UV,1.0);
	float dist=length(CAMERA_POSITION_WORLD-place);
	float air=clamp(1.-exp(-pow(dist*.012,1.50)),0.,.94);
	vec3 leaf=mix(tuft.rgb*.28,tuft.rgb*.94,smoothstep(.028,.26,tuft.g));
	leaf*=leaf_tint;
	if(painted_clusters){
		leaf=mix(vec3(.022,.052,.044),vec3(.072,.122,.088),smoothstep(.035,.21,tuft.g));
		air=1.-exp(-max(0.,dist-24.)*.012);
	}
	if (!painted_clusters && !interior_camera) {
		leaf*=vec3(.72,.86,.84);
		air=creek_veil(dist,place.y);
	}
	ALBEDO=mix(leaf,mist.rgb,air*.78);
	ALPHA=tuft.a;
	ALPHA_SCISSOR_THRESHOLD=.29;
}
