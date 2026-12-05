shader_type canvas_item;

uniform sampler2D brush_mask : filter_linear, repeat_disable;
uniform float panel_aspect = 2.0;

void fragment() {
	float art_aspect = TEXTURE_PIXEL_SIZE.y / TEXTURE_PIXEL_SIZE.x;
	vec2 cover = vec2(min(1.0, panel_aspect / art_aspect), min(1.0, art_aspect / panel_aspect));
	vec4 art = texture(TEXTURE, vec2(0.5) + (UV - vec2(0.5)) * cover);
	vec2 mask_uv = vec2(UV.x, 0.115 + 0.77 * UV.y + 0.08 * (UV.x - 0.5));
	float ink = texture(brush_mask, mask_uv).a;
	COLOR = vec4(art.rgb, art.a * smoothstep(0.0, 0.90, ink));
}
