shader_type canvas_item;

uniform vec4 paper_color : source_color = vec4(0.89, 0.86, 0.79, 1.0);
uniform float reward_light : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// Keep the width of the wash tied to the height of the game, even on wide phones.
	float x = UV.x * (SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x) * 0.5625;
	float y = UV.y;
	float edge = x + 0.031 * sin(y * 13.0 + 1.6)
		+ 0.017 * sin(y * 28.0 + x * 12.0)
		+ 0.009 * sin(y * 62.0 - x * 25.0);
	float mist = (1.0 - smoothstep(0.214, 0.434, edge)) * 0.94;
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
	vec3 paper = paper_color.rgb * vec3(1.0, 0.978, 0.950) * (0.986 + grain * 0.036 + 0.022 * sin(y * 12.0 + x * 7.0));

	vec2 light_position = (UV - vec2(0.492, 0.65)) * vec2(3.8, 4.0);
	float warm_haze = exp(-dot(light_position, light_position) * 2.3) * reward_light * 0.27;
	vec3 warm_light = mix(paper, vec3(1.0, 0.86, 0.64), 0.35);
	vec3 shade = vec3(0.22, 0.17, 0.12);
	float shaded_scene = 0.07 * (1.0 - mist);
	float reflected_light = warm_haze * (1.0 - mist);
	float opacity = mist + reflected_light + shaded_scene;
	vec3 color = (paper * mist + warm_light * reflected_light + shade * shaded_scene) / opacity;
	COLOR = vec4(color, opacity);
}
