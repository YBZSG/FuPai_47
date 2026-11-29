shader_type spatial;
uniform float light_blend = 0.;
render_mode cull_disabled, specular_disabled;
#include "res://scenes/gameplay/InkFields.gdshaderinc"
#include "res://scenes/gameplay/CreekGroundContact.gdshaderinc"

// UVs wrap the painted garment from seam to seam, and run cuff to shoulder.
// Unwrapped elements (face, steel, fan ribs) retain their hand-set ink values.
uniform sampler2D wash : repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D costume_paint : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D figure_colors : source_color, repeat_disable, filter_linear_mipmap;
instance uniform float pattern_start = 0.;
uniform vec3 sun_direction = vec3(.48,.84,-.28);
uniform float leaving = 1.0;
instance uniform bool folding_fan = false;
instance uniform bool steel_blade = false;
instance uniform bool warm_robe = false;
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
	if (UV.x>3.95 && COLOR.a>.003) {
		vec2 sample_uv=vec2(UV2.x,(pattern_start+UV2.y)/float(textureSize(cloth_motion,0).y));
		vec3 shift=textureLod(cloth_motion,sample_uv,0.).xyz*COLOR.a;
		if (hem_contact) {
			shift.y+=creek_hem_lift((MODEL_MATRIX*vec4(VERTEX,1.)).xyz+shift);
		}
		VERTEX+=transpose(MODEL_NORMAL_MATRIX)*shift;
	}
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
			cloth_offset(vec2(lo.x,UV2.y))) / max(hi.x-lo.x, 0.0001);
		cloth_dv_view = mat3(VIEW_MATRIX) * (cloth_offset(vec2(UV2.x,hi.y)) -
			cloth_offset(vec2(UV2.x,lo.y))) / max(hi.y-lo.y, 0.0001);
	}
	normal_world = safe_normalize(MODEL_NORMAL_MATRIX * NORMAL);
	sheet = VERTEX;
}

void fragment() {
	if (leaving<1.) {
		float front = mix(-.21,1.21,leaving);
		float position_on_paper = (1.-SCREEN_UV.x)*.69+SCREEN_UV.y*.31;
		float opacity = 1.-smoothstep(front-.21,front+.21,position_on_paper);
		if (interleaved_gradient_noise(FRAGCOORD.xy)>=opacity) { discard; }
	}
	float garment = step(.001,abs(UV.y));
	vec2 paper = vec2(1.-abs(fract(UV.x*1.5)*2.-1.),clamp(UV.y,.025,.975));
	float value = texture(wash,paper).r;
	float pooled_ink = 1.-smoothstep(.18,.39,value);
	float loaded = smoothstep(.39,.58,value);
	float painted = step(2.,UV.x);
	vec3 base = COLOR.rgb;
	bool atlas_figure = UV.x>3.95;
	if (atlas_figure) {
		base=texture(figure_colors,UV-vec2(4.,0.)).rgb;
	} else if (painted>.5) {
		vec3 dye_wash = texture(costume_paint,vec2(UV.x-2.,UV.y),1.).rgb;
		base = mix(base,dye_wash,.40);
	}
	vec3 surface_world = safe_normalize(normal_world);
	if (cloth_region.z>0.) {
		vec3 dx = dFdx(unbent_view), dy = dFdy(unbent_view);
		vec2 uvx = dFdx(UV2), uvy = dFdy(UV2);
		vec3 original = safe_normalize(cross(dx,dy));
		vec3 up = VIEW_MATRIX[1].xyz;
		vec3 folded = safe_normalize(cross(dx+cloth_du_view*uvx.x+cloth_dv_view*uvx.y+up*dFdx(hem_lift),
			dy+cloth_du_view*uvy.x+cloth_dv_view*uvy.y+up*dFdy(hem_lift)));
		// Carry the artist's smooth normal through the bend of the fabric.
		NORMAL = safe_normalize(NORMAL+.68*(folded-original)*(dot(original,NORMAL)<0. ? -1. : 1.));
		surface_world = safe_normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz);
	}
	float light = dot(surface_world,safe_normalize(sun_direction));
	// Broad ink values follow the actual folded surface under the warm key.
	float shadow = 1.-smoothstep(-.21,.27,light);
	float seam = (1.-smoothstep(.035,.10,min(fract(UV.x),1.-fract(UV.x))))*smoothstep(.08,.35,UV.y);
	// Cloth grain stays quieter than the geometry's large light and dark planes.
	float dye = mix(1.,1.008-.10*pooled_ink+.015*loaded-.025*seam,garment*(1.-painted));
	vec3 color = base*dye*mix(vec3(1.16,1.08,.95),vec3(.54,.68,.72),shadow);
	// The shaded side of the coat receives the shallows' blue-green bounce.
	color += base*vec3(.038,.092,.103)*shadow*(1.-smoothstep(.06,.75,surface_world.y));
	if (atlas_figure) {
		// The painted folds carry their own shadows. Give the neutral fabric a shared
		// daylight range with cool slate on the traveler and warm gray on the fan master.
		color = base*mix(vec3(1.27,1.19,1.08),vec3(.84,.92,.95),shadow);
		vec3 pigment = OUTPUT_IS_SRGB ? base*base : base;
		float mask_value = dot(pigment,vec3(.26,.58,.16));
		float red_ink = pigment.r-min(pigment.g,pigment.b);
		float fabric = smoothstep(.048,.145,mask_value)*(1.-smoothstep(.045,.115,red_ink));
		vec3 dye_tone = warm_robe ? vec3(1.24,1.13,.91) : vec3(.78,.94,1.15);
		color *= mix(vec3(1.),dye_tone,fabric);
		if (OUTPUT_IS_SRGB) {
			color = mix(color,sqrt(color),.20*fabric);
		}
	}
	vec3 surface_normal = safe_normalize(NORMAL);
	float facing = abs(dot(surface_normal,VIEW));
	float charcoal=1.-smoothstep(.018,.075,max(base.r,max(base.g,base.b)));
	ALBEDO = color;
	ALBEDO *= 1.-.40*charcoal;
	if (folding_fan) {
		float original = dot(base,vec3(.28,.59,.13));
		float leaf = smoothstep(.13,.47,original);
		float wash_line = texture(wash,clamp(vec2(.52+sheet.y,1.+sheet.z*1.6),.01,.99)).r;
		vec3 paper_fiber = mix(vec3(.55,.435,.285),vec3(.78,.686,.515),smoothstep(.23,.72,wash_line));
		vec3 bamboo = mix(vec3(.038,.027,.015),vec3(.14,.088,.040),smoothstep(.10,.39,original));
		ALBEDO = mix(bamboo,paper_fiber,leaf)*mix(1.03,.72,shadow)*mix(.82,1.,facing);
	}
	if (steel_blade) {
		float bevel = 1.-smoothstep(.004,.017+min(.008,fwidth(UV.x)),UV.x);
		vec3 half_vector = safe_normalize(VIEW+mat3(VIEW_MATRIX)*safe_normalize(sun_direction));
		float specular = pow(abs(dot(surface_normal,half_vector)),10.);
		vec3 steel = mix(vec3(.105,.170,.193),vec3(.30,.35,.35),smoothstep(-.24,.62,light));
		vec3 honed = mix(vec3(.30,.42,.46),vec3(1.05,.96,.77),.26+.74*specular);
		ALBEDO = mix(steel,honed,bevel);
	}
	float contour = ink_calligraphic_contour(facing, light, (INV_VIEW_MATRIX * vec4(unbent_view, 1.0)).xyz);
	ALBEDO *= mix(vec3(1.0), vec3(.32,.43,.40), contour * (atlas_figure ? .50 : .92));
	float direct=light_blend*(atlas_figure ? .56 : 1.);
	EMISSION=ALBEDO*(1.-direct*.69);
	ALBEDO*=direct;
}
void light(){
	DIFFUSE_LIGHT+=LIGHT_COLOR*ATTENUATION*(.28+.72*smoothstep(-.08,.22,dot(NORMAL,LIGHT)))/3.14159265;
}
