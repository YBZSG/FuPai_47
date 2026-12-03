shader_type spatial;
uniform float light_blend = 0.;
render_mode cull_disabled, specular_disabled;
#include "res://scenes/gameplay/InkFields.gdshaderinc"
#include "res://scenes/gameplay/ClothLighting.gdshaderinc"
#include "LanternWash.gdshaderinc"
#include "CreekPalette.gdshaderinc"
#include "CreekTravelerGeometry.gdshaderinc"

// UVs wrap the painted garment from seam to seam, and run cuff to shoulder.
// Unwrapped elements (face, steel, fan ribs) retain their hand-set ink values.
uniform sampler2D wash : repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D costume_paint : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D figure_colors : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D cast_normals : hint_normal, repeat_disable, filter_linear_mipmap;
uniform float cast_relief = 0.;
uniform bool traveler_atlas = false;
uniform sampler2D traveler_ink_guide : repeat_disable, filter_linear_mipmap;
uniform vec3 sun_direction = vec3(.48,.84,-.28);
uniform bool moonlit = false;
uniform vec4 lantern = vec4(0.);
uniform vec4 lantern_fill = vec4(0.);
varying vec3 traveler_key;

void fragment() {
	creek_figure_fade(FRAGCOORD.xy,SCREEN_UV);
	float garment = step(.001,abs(UV.y));
	vec2 cloth_paper = 1.-abs(fract(UV*vec2(2.1,1.55))*2.-1.);
	vec2 paper = traveler_atlas ? cloth_paper : vec2(1.-abs(fract(UV.x*1.5)*2.-1.),clamp(UV.y,.025,.975));
	float value = texture(wash,paper).r;
	float pooled_ink = 1.-smoothstep(.18,.39,value);
	float loaded = smoothstep(.39,.58,value);
	float painted = step(2.,UV.x);
	vec3 base = COLOR.rgb;
	bool atlas_figure = traveler_atlas || UV.x>3.95;
	if (atlas_figure) {
		base=texture(figure_colors,traveler_atlas ? UV : UV-vec2(4.,0.)).rgb;
		if (sleeve_linen && !FRONT_FACING) {
			base *= vec3(.77,.76,.74);
		}
	} else if (painted>.5) {
		vec3 dye_wash = texture(costume_paint,vec2(UV.x-2.,UV.y),1.).rgb;
		base = mix(base,dye_wash,.40);
	}
	vec3 surface_world = safe_normalize(normal_world);
	vec3 skinned_normal = safe_normalize(NORMAL);
	if (atlas_figure) {
		NORMAL = cloth_fold_normal(skinned_normal,unbent_view,VERTEX);
		if(cast_relief>0. && UV.x>3.95 && !sleeve_linen){
			vec2 relief=(texture(cast_normals,UV-vec2(4.,0.)).rg*2.-1.)*cast_relief;
			NORMAL=safe_normalize(TANGENT*relief.x+BINORMAL*relief.y+NORMAL*sqrt(max(.001,1.-dot(relief,relief))));
		}
		surface_world = safe_normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	} else if (cloth_region.z>0.) {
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
		color = base;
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
	if (!traveler_atlas) {
		float contour = ink_calligraphic_contour(facing, light, (INV_VIEW_MATRIX * vec4(unbent_view, 1.0)).xyz);
		ALBEDO *= mix(vec3(1.0), vec3(.32,.43,.40), contour * (atlas_figure ? .50 : .92));
	}
	if (atlas_figure && COLOR.r<.1) { ALBEDO=vec3(0.); }
	bool neck_piece = scholar_headwear || scholar_collar_piece;
	vec3 neck_ink = neck_piece ? texture(scholar_neck_mask,UV-vec2(4.,0.)).rgb : vec3(0.);
	bool scholar_trim = scholar_headwear && max(max(head_accessory.x,head_accessory.y),neck_ink.g)>.001;
	if (traveler_silhouette && (!scholar_headwear || scholar_trim)) {
		ALBEDO = vec3(0.);
		EMISSION = vec3(0.);
		traveler_key = vec3(0.);
		if (scholar_headwear) {
			vec2 part = smoothstep(vec2(.32), vec2(.64), head_accessory);
			vec3 wood = vec3(.36,.263,.177);
			vec3 ribbon = vec3(.53,.485,.411);
			vec3 band = mix(vec3(.242,.216,.178),ribbon,neck_ink.b);
			band *= mix(.88,1.,COLOR.r);
			if (!OUTPUT_IS_SRGB) {
				wood = pow((wood+.055)/1.055,vec3(2.4));
				ribbon = pow((ribbon+.055)/1.055,vec3(2.4));
				band = pow((band+.055)/1.055,vec3(2.4));
			}
			ALBEDO = mix(mix(ribbon*part.y,band,neck_ink.g),wood,part.x);
			EMISSION = ALBEDO*.53;
		}
	} else if (traveler_atlas) {
		vec3 pigment = OUTPUT_IS_SRGB ? base : sqrt(base);
		float brightness = dot(pigment, vec3(.213, .715, .072));
		vec4 guide = texture(traveler_ink_guide, UV);
		vec2 slope = (255.*guide.rg-128.)/127.;
		vec3 ink_normal = safe_normalize(surface_normal + TANGENT*slope.x + BINORMAL*slope.y);
		vec3 paper_light = mat3(VIEW_MATRIX)*cloth_paper_light(sun_direction);
		float ink_light = dot(ink_normal, paper_light);
		float coat = smoothstep(.035, .155, guide.a);
		float red = smoothstep(.092, .174, pigment.r-max(pigment.g, pigment.b));
		coat *= 1.-red;
		float shade = ink_light - .26*guide.b - .12*coat + .20*coat*(value-.5);
		vec2 bands = creek_ink_bands(shade, .041);

		// Keep the ash gray of the action sprites warm across all three values.
		vec3 cloth = cloth_tones(vec3(.307, .278, .241), vec3(.505, .440, .398), vec3(.617, .536, .493), bands);
		cloth *= .96 + .20*(brightness-.42) + .12*(value-.50);
		float seams = smoothstep(.219, .554, guide.a);
		float brush_edge = cloth_brush_edge(facing, bands.x, value);

		// Geometry locates the folds. The key light determines which side carries the ink.
		vec3 form = cloth_ink_strokes(VERTEX, skinned_normal, facing, paper_light);
		float form_ink = form.x;
		float ridge_light = form.y;
		cloth *= 1. + .09*ridge_light;

		float bend = smoothstep(.048, .169, length(slope));
		vec3 marks = cloth_paper_marks(shade, bend, seams, value, brush_edge, form);
		cloth = mix(cloth, CLOTH_INK_COLOR, marks.x);
		cloth = mix(cloth, CLOTH_PEN_COLOR, marks.z);

		vec3 carbon = vec3(.126, .162, .162);

		vec3 scarf = mix(vec3(.33, .118, .116), vec3(.570, .198, .179), bands.x);
		scarf = mix(scarf, vec3(.686, .265, .217), bands.y);
		scarf *= .88 + .36*brightness;
		scarf = mix(scarf, carbon, brush_edge*.49);
		scarf = mix(scarf, min(scarf,CLOTH_PEN_COLOR), .49*form.z);
		vec3 hat = mix(vec3(.099, .107, .104), vec3(.232, .236, .219), .60*bands.x+.40*bands.y);
		hat *= .72 + .70*brightness;
		hat = mix(hat, carbon*.62, brush_edge*.62);

		vec3 fill = creek_ink_palette(bands);
		vec3 key = mix(mix(vec3(.13, .15, .17), vec3(.26, .24, .20), bands.x),
			vec3(.38, .34, .26), bands.y);
		if (OUTPUT_IS_SRGB) {
			key = sqrt(fill + key) - sqrt(fill);
			fill = sqrt(fill);
		} else {
			cloth *= cloth;
			scarf *= scarf;
			hat *= hat;
		}
		vec3 rendered = mix(ALBEDO*fill, cloth, .94*coat);
		rendered = mix(rendered, scarf, .88*red);
		EMISSION = traveler_hat ? hat : rendered;
		float paint = traveler_hat ? 1. : max(.94*coat, .88*red);
		ALBEDO *= 1.-.89*paint;
		if (traveler_trousers) {
			float trouser_value = 1. + .09*ridge_light - .38*form_ink - .19*form.z;
			float cloth_value = OUTPUT_IS_SRGB ? trouser_value : trouser_value*trouser_value;
			EMISSION *= cloth_value;
			ALBEDO *= cloth_value;
		}
		traveler_key = key;
	} else if (atlas_figure) {
		// Light from the open river and sky still models the folds in the cliff's cast shadow.
		float sky = dot(surface_world,normalize(vec3(-.42,.75,.51)));
		float sky_band = smoothstep(-.52,-.05,sky)*.45+smoothstep(.12,.48,sky)*.55;
		vec3 bounce=mix(vec3(.26,.34,.37),vec3(.76,.80,.76),sky_band);
		if (scholar_linen) {
			float fabric = smoothstep(.075,.24,dot(base,vec3(.24,.65,.11)));
			vec3 linen_light = normalize(vec3(-.52,.56,.64));
			vec3 view_light = mat3(VIEW_MATRIX)*linen_light;
			// The robe has a coarse simulation cage. Its smooth skin normal carries
			// the broad light, with a smaller contribution from the moving cloth.
			vec3 linen_normal = safe_normalize(mix(skinned_normal,NORMAL,.18));
			float turn = dot(linen_normal,view_light);
			float cloth_facing = abs(dot(linen_normal,VIEW));
			vec2 bands = creek_ink_bands(turn,.11);
			vec3 linen = cloth_tones(vec3(.34,.39,.40),vec3(.73,.77,.75),vec3(1.,1.02,.98),bands);
			vec3 form = cloth_ink_strokes(VERTEX,skinned_normal,cloth_facing,view_light);
			float in_fold = (.25+.55*(1.-smoothstep(.52,.91,COLOR.r)))*smoothstep(.18,.54,cloth_facing);
			float edge = cloth_brush_edge(cloth_facing,bands.x,value);
			vec3 marks = cloth_paper_marks(turn,in_fold,0.,value,edge*.23,form*in_fold);
			bounce=mix(bounce,linen*mix(.68,1.,COLOR.r),fabric);
			vec3 ink = OUTPUT_IS_SRGB ? CLOTH_INK_COLOR : CLOTH_INK_COLOR*CLOTH_INK_COLOR;
			ALBEDO = mix(ALBEDO,min(ALBEDO,ink),fabric*(.56*marks.x+.19*marks.z));
		}
		EMISSION=ALBEDO*(OUTPUT_IS_SRGB?sqrt(bounce):bounce);
	} else {
		EMISSION=ALBEDO*(1.-light_blend*.69);
		ALBEDO*=light_blend;
	}
	if (scholar_linen) {
		float skin = neck_piece ? (scholar_trim ? 0. : neck_ink.r) : float(traveler_silhouette);
		SPECULAR = .5*(1.-skin);
	}
	if (neck_piece && !scholar_trim) {
		ALBEDO *= 1.-neck_ink.r;
		EMISSION *= 1.-neck_ink.r;
	}
	if (moonlit) {
		// The dark cloth keeps its painted values as it moves from moonlight into a lamp pool.
		vec3 place = (INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz;
		vec3 tint = lantern_cloth_tint(place, surface_world, lantern, lantern_fill, OUTPUT_IS_SRGB);
		EMISSION*=tint;
		ALBEDO*=tint;
	}
}
void light(){
	if (traveler_atlas) {
		if (LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT += traveler_key * LIGHT_COLOR * ATTENUATION / PI;
	} else if(UV.x>3.95){
		if(LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT+=ink_key(NORMAL,LIGHT,LIGHT_COLOR,OUTPUT_IS_SRGB)*ATTENUATION;
	} else {
		DIFFUSE_LIGHT+=LIGHT_COLOR*ATTENUATION*(.28+.72*smoothstep(-.08,.22,dot(NORMAL,LIGHT)))/PI;
	}
}
