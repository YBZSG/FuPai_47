// Tonal tints shared by cloth, pine ink, and the banks of the creek.
const vec3 CREEK_COOL_INK = vec3(.40, .48, .51);
const vec3 CREEK_GRAY_GREEN = vec3(.73, .74, .70);
const vec3 CREEK_WARM_PAPER = vec3(.91, .87, .79);

vec2 creek_ink_bands(float light, float softness) {
	float width = clamp(1.35*fwidth(light), softness, .20);
	return vec2(smoothstep(-.26-width, -.26+width, light),
		smoothstep(.40-width, .40+width, light));
}

vec3 creek_ink_palette(vec2 bands) {
	return mix(mix(CREEK_COOL_INK, CREEK_GRAY_GREEN, bands.x), CREEK_WARM_PAPER, bands.y);
}
