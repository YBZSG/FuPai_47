shader_type spatial;
uniform float light_blend = 0.;
render_mode cull_disabled, specular_disabled;
#include "res://scenes/gameplay/InkFields.gdshaderinc"
#include "res://scenes/gameplay/CreekGroundContact.gdshaderinc"

// UVs wrap the painted garment from seam to seam, and run cuff to shoulder.
// Unwrapped elements (face, steel, fan ribs) retain their hand-set ink values.
uniform sampler2D wash : repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D costume_paint : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform vec3 sun_direction = vec3(.48,.84,-.28);
uniform float leaving = 1.0;
instance uniform bool folding_fan = false;
uniform sampler2D cloth_motion : filter_linear, repeat_disable;
instance uniform vec4 cloth_region = vec4(0.);
instance uniform bool hem_contact = false;
instance uniform vec4 forearm_rotation = vec4(0.,0.,0.,1.);
varying vec3 normal_world;
varying vec3 sheet;
varying vec3 unbent_view;
varying vec3 cloth_du_view;
varying vec3 cloth_dv_view;
varying float hem_lift;

vec3 cloth_offset(vec2 uv) {
	return textureLod(cloth_motion, cloth_region.xy + uv * cloth_region.zw, 0.).xyz;
}

void vertex() {
	if (dot(forearm_rotation.xyz,forearm_rotation.xyz)>.000001) {
		// The palm follows the wrist. Skin under the cuff and its top follow the ulna.
		vec4 rotation = forearm_rotation.w<0. ? -forearm_rotation : forearm_rotation;
		vec4 q = normalize(mix(vec4(0.,0.,0.,1.),rotation,smoothstep(.002,.095,VERTEX.y)));
		VERTEX += 2.*cross(q.xyz,cross(q.xyz,VERTEX)+q.w*VERTEX);
		NORMAL += 2.*cross(q.xyz,cross(q.xyz,NORMAL)+q.w*NORMAL);
	}
	unbent_view = (MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;
	hem_lift = 0.;
	if (cloth_region.z>0.) {
		vec3 displacement = cloth_offset(UV2);
		if (hem_contact) {
			hem_lift = creek_hem_lift((MODEL_MATRIX*vec4(VERTEX,1.)).xyz+displacement);
			displacement.y += hem_lift;
		}
		VERTEX += transpose(MODEL_NORMAL_MATRIX)*displacement;
		// Sample across the control mesh, including one-sided differences at seams.
		// This keeps highlights continuous as a fold crosses a simulation cell.
		vec2 step_uv = .65 / (vec2(textureSize(cloth_motion, 0)) * cloth_region.zw);
		vec2 lo = max(vec2(0.), UV2 - step_uv);
		vec2 hi = min(vec2(1.), UV2 + step_uv);
		cloth_du_view = mat3(VIEW_MATRIX) * (cloth_offset(vec2(hi.x,UV2.y)) -
			cloth_offset(vec2(lo.x,UV2.y))) / (hi.x-lo.x);
		cloth_dv_view = mat3(VIEW_MATRIX) * (cloth_offset(vec2(UV2.x,hi.y)) -
			cloth_offset(vec2(UV2.x,lo.y))) / (hi.y-lo.y);
	}
	normal_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	sheet = VERTEX;
}

void fragment() {
	if (leaving<1.) {
		float front = mix(-.21,1.21,leaving);
		float position_on_paper = (1.-SCREEN_UV.x)*.69+SCREEN_UV.y*.31;
		float opacity = 1.-smoothstep(front-.21,front+.21,position_on_paper);
		float stipple = fract(52.9829189*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))));
		if (stipple>=opacity) { discard; }
	}
	float garment = step(.001,abs(UV.y));
	vec2 paper = vec2(1.-abs(fract(UV.x*1.5)*2.-1.),clamp(UV.y,.025,.975));
	float value = texture(wash,paper).r;
	float pooled_ink = 1.-smoothstep(.18,.39,value);
	float loaded = smoothstep(.39,.58,value);
	float painted = step(2.,UV.x);
	vec3 base = COLOR.rgb;
	if (painted>.5) {
		vec3 dye_wash = texture(costume_paint,vec2(UV.x-2.,UV.y),1.).rgb;
		base = mix(base,dye_wash,.40);
	}
	vec3 surface_world = normalize(normal_world);
	if (cloth_region.z>0.) {
		vec3 dx = dFdx(unbent_view), dy = dFdy(unbent_view);
		vec2 uvx = dFdx(UV2), uvy = dFdy(UV2);
		vec3 original = normalize(cross(dx,dy));
		vec3 up = VIEW_MATRIX[1].xyz;
		vec3 folded = normalize(cross(dx+cloth_du_view*uvx.x+cloth_dv_view*uvx.y+up*dFdx(hem_lift),
			dy+cloth_du_view*uvy.x+cloth_dv_view*uvy.y+up*dFdy(hem_lift)));
		// Carry the artist's smooth normal through the bend of the fabric.
		NORMAL = normalize(NORMAL+.68*(folded-original)*(dot(original,NORMAL)<0. ? -1. : 1.));
		surface_world = normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz);
	}
	float light = dot(surface_world,normalize(sun_direction));
	// Broad ink values follow the actual folded surface under the warm key.
	float shadow = 1.-smoothstep(-.21,.27,light);
	float seam = (1.-smoothstep(.035,.10,min(fract(UV.x),1.-fract(UV.x))))*smoothstep(.08,.35,UV.y);
	// Cloth grain stays quieter than the geometry's large light and dark planes.
	float dye = mix(1.,1.008-.10*pooled_ink+.015*loaded-.025*seam,garment*(1.-painted));
	vec3 color = base*dye*mix(vec3(1.09,1.035,.95),vec3(.61,.64,.61),shadow);
	float facing = abs(dot(normalize(NORMAL),VIEW));
	float charcoal=1.-smoothstep(.018,.075,max(base.r,max(base.g,base.b)));
	ALBEDO = color;
	ALBEDO *= 1.-.40*charcoal;
	if (folding_fan) {
		float original = dot(base,vec3(.28,.59,.13));
		float leaf = smoothstep(.14,.36,original);
		float wash_line = texture(wash,clamp(vec2(.52+sheet.y,1.+sheet.z*1.6),.01,.99)).r;
		vec3 silk = mix(vec3(.32,.335,.277),vec3(.58,.60,.51),smoothstep(.23,.72,wash_line));
		ALBEDO = mix(vec3(.034,.038,.032),silk,leaf)*mix(.89,1.,1.-shadow);
	}
	ALBEDO *= mix(vec3(1.0),vec3(.32,.43,.40),ink_contour(facing)*.92);
	EMISSION=ALBEDO*(1.-light_blend*.69);
	ALBEDO*=light_blend;
}
void light(){
	DIFFUSE_LIGHT+=LIGHT_COLOR*ATTENUATION*(.28+.72*smoothstep(-.08,.22,dot(NORMAL,LIGHT)))/3.14159265;
}
