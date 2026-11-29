shader_type canvas_item;
render_mode unshaded;
#include "res://scenes/gameplay/InkFields.gdshaderinc"


uniform float reveal : hint_range(0.0, 1.0) = 1.0;
uniform bool pigment_grade = false;
uniform bool night_grade = false;

varying vec4 brush_tint;

void vertex() { brush_tint = COLOR; }

void fragment() {
	vec4 tex_c = texture(TEXTURE, UV);
	vec4 paint = tex_c * brush_tint;
	float paper_depth = (1.0 - UV.x) * .69 + UV.y * .31;
	float edge_width = pigment_grade ? .095 : .21;
	float extent = edge_width + (pigment_grade ? .018 : 0.0);
	float front = mix(-extent, 1.0 + extent, reveal);
	// Organic paper-bleed reveal edge.
	float fiber = xuan_paper_grain(UV * vec2(260.0, 146.0));
	float opacity = 1.0 - smoothstep(front - edge_width, front + edge_width, paper_depth + fiber * .028);

	// 保留纸白与青灰中间调，明暗取自画面本身。
	float value = dot(paint.rgb, vec3(.24, .61, .15));
	if (pigment_grade) {
		// 4-tap Pigment Pooling (水墨边缘积色): subtly darkens tone boundaries to weld 3D onto Xuan paper.
		vec2 px = TEXTURE_PIXEL_SIZE * 1.15;
		vec4 s_l = texture(TEXTURE, UV - vec2(px.x, 0.0));
		vec4 s_r = texture(TEXTURE, UV + vec2(px.x, 0.0));
		vec4 s_d = texture(TEXTURE, UV - vec2(0.0, px.y));
		vec4 s_u = texture(TEXTURE, UV + vec2(0.0, px.y));
		float min_a = min(min(s_l.a, s_r.a), min(s_d.a, s_u.a));
		float ll = dot(s_l.rgb, vec3(.24, .61, .15));
		float lr = dot(s_r.rgb, vec3(.24, .61, .15));
		float ld = dot(s_d.rgb, vec3(.24, .61, .15));
		float lu = dot(s_u.rgb, vec3(.24, .61, .15));
		float grad = length(vec2(lr - ll, lu - ld));
		float pool = smoothstep(0.045, 0.24, grad) * smoothstep(0.5, 0.95, min_a);
		vec3 pool_tint = night_grade ? vec3(.72, .80, .90) : vec3(.76, .81, .78);
		paint.rgb *= mix(vec3(1.0), pool_tint, pool * .26);

		float light = smoothstep(.31, .78, value);
		vec3 shadow = night_grade ? vec3(.89, .996, 1.065) : vec3(.91, 1.032, 1.007);
		vec3 highlight = night_grade ? vec3(1.025, 1.019, .993) : vec3(1.025, 1.016, .976);
		paint.rgb *= mix(shadow, highlight, light);

		// Xuan-paper fiber shows through pale paper and midtones, absorbed under dense dark ink.
		float paper_show = smoothstep(0.14, 0.85, value) * (night_grade ? 0.022 : 0.036);
		paint.rgb *= 1.0 + fiber * paper_show;

	} else {
		float paper = smoothstep(.45, .93, value);
		paint.rgb *= mix(vec3(.960, 1.010, .988), vec3(1.009, 1.005, .980), paper);
		paint.rgb *= 1.0 + fiber * smoothstep(0.18, 0.88, value) * 0.024;
	}
	COLOR = vec4(dither_tpdf(paint.rgb, FRAGCOORD.xy), paint.a * opacity);
}
