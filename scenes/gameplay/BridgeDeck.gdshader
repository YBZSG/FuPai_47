shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://scenes/gameplay/InkFields.gdshaderinc"
#include "CampaignArchitectureInk.gdshaderinc"

uniform sampler2D limestone : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool paving = false;
uniform bool masonry = false;
uniform bool timber = false;
uniform bool moonlit = false;
uniform int contact_count = 0;
uniform vec4 contacts[12];
varying vec3 position_world;
varying vec3 face_world;

// Material variation stays on the stone. Godot evaluates highlights from the
// lights, view, surface normal and roughness, including their shadow maps.
float mottling(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash12(i),hash12(i+vec2(1.,0.)),f.x),
	           mix(hash12(i+vec2(0.,1.)),hash12(i+vec2(1.)),f.x),f.y);
}

void vertex() {
	position_world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	face_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	// Both bridge generators store unbent, continuous route coordinates in UV.
	vec2 meters = UV / (timber ? vec2(.32) : vec2(.31,.28));
	float coarse = mottling(position_world.xz*.40+position_world.y*.18);
	float aa = max(.003,max(fwidth(meters.x),fwidth(meters.y))*.58);
	float seam = 0.;
	float bevel = 0.;
	float slab = .5;
	vec2 offset = vec2(0.);
	if (masonry || (paving && abs(face_world.y)>.64)) {
		// Joints follow the curved route. The paving and wall courses have different dimensions.
		float course_height = masonry ? .43 : .68;
		float row = floor(meters.y/course_height);
		float width = mix(1.10,1.78,hash12(vec2(row,11.))) * (masonry ? .70 : 1.);
		vec2 course = vec2(meters.x/width + hash12(vec2(row,19.)), meters.y/course_height);
		vec2 cell = floor(course);
		vec2 lip = .5-abs(fract(course)-.5);
		float edge = min(lip.x*width,lip.y*course_height);
		seam = 1.-smoothstep(.007-aa,.022+aa,edge);
		bevel = 1.-smoothstep(.005,.052+aa,edge);
		slab = hash12(cell);
		offset = vec2(slab,hash12(cell+vec2(8.,-13.)));
	}
	float tint;
	float height;
	float rough;
	if (timber) {
		float fibre = mottling(meters*vec2(20.,1.35));
		tint = .81+.16*coarse+.17*fibre;
		height = .003*fibre;
		rough = .72+.09*coarse;
	} else {
		// One physical grain scale on the deck, cut voussoirs, parapets and abutments.
		vec3 p = position_world/2.7;
		vec3 w = pow(abs(normalize(face_world)),vec3(5.));
		w /= max(dot(w,vec3(1.)),.0001);
		vec3 dx=dFdx(p), dy=dFdy(p);
		vec3 rock = textureGrad(limestone,p.zy+offset,dx.zy,dy.zy).rgb*w.x
		          + textureGrad(limestone,p.xz+offset,dx.xz,dy.xz).rgb*w.y
		          + textureGrad(limestone,p.xy+offset,dx.xy,dy.xy).rgb*w.z;
		tint = (.91+.13*slab+.10*(coarse-.5)
				+.95*(rock.r-.5)+.22*(rock.g-.5))*(1.-.29*seam);
		height = (masonry ? .014 : .009)*(rock.b-.5)-.003*bevel;
		rough = mix(clamp(.72+.12*slab-.30*(rock.b-.5),.62,.87),.92,seam);
	}
	vec3 stone = COLOR.rgb * (moonlit ? vec3(.70,.71,.76) : vec3(.98,.96,.90));
	float contact = 0.;
	for (int i=0; i<contact_count; i++) {
		vec2 d = (position_world.xz-contacts[i].xz)*vec2(1.8,4.);
		contact = max(contact,exp(-dot(d,d)*1.8)*contacts[i].w
		              *(1.-smoothstep(.12,.42,abs(position_world.y-contacts[i].y))));
	}
	ALBEDO = stone*tint*(1.-.27*contact);
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec3 across = cross(py,NORMAL);
	vec3 along = cross(NORMAL,px);
	float determinant = dot(px,across);
	vec3 gradient = across*dFdx(height) + along*dFdy(height);
	NORMAL = normalize(NORMAL-sign(determinant)*gradient/max(abs(determinant),.000001));
	EMISSION = ALBEDO*(moonlit ? vec3(.23,.29,.39) : vec3(.14,.13,.10));
	ROUGHNESS = rough;
	#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		if (!paving && !timber) {
			ROUGHNESS = ARCHITECTURE_ROUGHNESS;
		}
	#endif
	SPECULAR = timber ? .17 : .24;
}

