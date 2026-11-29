shader_type canvas_item;
render_mode unshaded;

varying vec4 brush_tint;

void vertex() {
	brush_tint = COLOR;
}

void fragment() {
	vec4 paint = texture(TEXTURE, UV);
	float value = dot(paint.rgb, vec3(.24, .61, .15));
	float wash = value * (1.28 - .28 * value);
	float warm_bark = smoothstep(.005, .035, paint.r - paint.g + .4 * (paint.r - paint.b));
	// 松针接山坡的青灰，树皮飞白收成暖灰干笔。
	vec3 needles = mix(vec3(.163, .205, .175), vec3(.695, .725, .610), wash);
	vec3 bark = mix(vec3(.212, .205, .176), vec3(.658, .604, .504), wash);
	COLOR = vec4(mix(needles, bark, warm_bark) * brush_tint.rgb, paint.a * brush_tint.a);
}
