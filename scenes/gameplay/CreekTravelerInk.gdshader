shader_type spatial;
render_mode unshaded, cull_disabled;

// UVs wrap the painted garment from seam to seam, and run cuff to shoulder.
// Unwrapped elements (face, steel, fan ribs) retain their hand-set ink values.
uniform sampler2D wash : repeat_disable, filter_linear_mipmap_anisotropic;
varying vec3 normal_world;

void vertex() {
	normal_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float garment = step(.001,abs(UV.y));
	vec2 paper = vec2(1.-abs(fract(UV.x*1.5)*2.-1.),clamp(UV.y,.025,.975));
	float value = texture(wash,paper).r;
	float pooled_ink = 1.-smoothstep(.18,.39,value);
	float loaded = smoothstep(.39,.58,value);
	vec3 base = COLOR.rgb;
	float light = dot(normalize(normal_world),normalize(vec3(.48,.84,-.28)));
	// Ink stays matte across a turning sleeve. The broad mark has priority
	// over the small changes of surface normal around a fold.
	float shadow = 1.-smoothstep(-.32,-.06,light+.16*(value-.38));
	float dye = mix(1.,.99-.48*pooled_ink+.065*loaded,garment);
	vec3 color = base*dye*mix(vec3(1.01,1.01,.98),vec3(.81,.85,.82),shadow);
	float edge = 1.-smoothstep(.035,.13+.055*pooled_ink,abs(dot(normalize(NORMAL),VIEW)));
	ALBEDO = mix(color,color*vec3(.39,.45,.43),edge*garment);
}
