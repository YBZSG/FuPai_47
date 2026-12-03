#include "res://scenes/gameplay/CreekGroundContact.gdshaderinc"

uniform bool scholar_linen = false;
instance uniform bool sleeve_linen = false;
instance uniform float pattern_start = 0.;
uniform float leaving = 1.0;
uniform float page_opacity = 1.0;
instance uniform bool folding_fan = false;
instance uniform bool steel_blade = false;
instance uniform bool traveler_hat = false;
instance uniform bool traveler_trousers = false;
instance uniform bool traveler_silhouette = false;
instance uniform bool scholar_headwear = false;
instance uniform bool scholar_collar_piece = false;
uniform sampler2D scholar_neck_mask : hint_default_black, repeat_disable, filter_linear_mipmap;
uniform sampler2D cloth_motion : filter_linear, repeat_disable;
instance uniform vec4 cloth_region = vec4(0.);
instance uniform bool hem_contact = false;
instance uniform vec4 forearm_rotation = vec4(0.,0.,0.,1.);

varying vec3 normal_world;
varying vec2 head_accessory;
varying vec3 sheet;
varying vec3 unbent_view;
varying vec3 cloth_du_view;
varying vec3 cloth_dv_view;
varying float hem_lift;

vec3 cloth_offset(vec2 uv) {
	return textureLod(cloth_motion, cloth_region.xy + uv * cloth_region.zw, 0.).xyz;
}

void vertex() {
	head_accessory = vec2(0.);
	if (scholar_headwear) {
		head_accessory.x = float(UV2.x > 1.5 && UV2.x < 2.5);
		head_accessory.y = float(UV2.y > 1. || UV2.x > 2.5);
	}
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
#ifdef FIGURE_OUTLINE
	float weight = folding_fan ? .38 : (steel_blade ? .62 : (traveler_hat ? .79 : 1.));
	POSITION = figure_outline_clip(VERTEX,NORMAL,MODELVIEW_MATRIX,MODELVIEW_NORMAL_MATRIX,
		PROJECTION_MATRIX,VIEWPORT_SIZE,weight);
#endif
}

void creek_figure_fade(vec2 pixel, vec2 screen_uv) {
	if (page_opacity<1. && interleaved_gradient_noise(pixel)>=page_opacity) { discard; }
	if (leaving<1.) {
		float front = mix(-.21,1.21,leaving);
		float position_on_paper = (1.-screen_uv.x)*.69+screen_uv.y*.31;
		float opacity = 1.-smoothstep(front-.21,front+.21,position_on_paper);
		// The painted hermit overlays the model at the bank. Keep his silhouette
		// solid until the ink covers it, then reveal the bank along one edge.
		float cutoff = scholar_linen ? .075 : interleaved_gradient_noise(pixel);
		if (opacity<=cutoff) { discard; }
	}
}
