shader_type spatial;
render_mode specular_disabled;

uniform sampler2D cliff_paint : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D limestone : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wash : repeat_enable, filter_linear_mipmap;

varying vec3 place;
varying vec3 stone_normal;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	stone_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(stone_normal);
	vec3 w = pow(abs(n), vec3(3.0));
	w /= dot(w, vec3(1.0));
	// Project the stone in metres so the vein scale continues across the small talus.
	vec2 grain_uv = vec2(dot(place.xz, vec2(.17,.09)), -.29*place.y + .046*place.x);
	float brush = texture(cliff_paint, grain_uv).g;
	vec3 mineral = texture(limestone,place.zy*.34).rgb*w.x
		+ texture(limestone,place.xz*.34).rgb*w.y
		+ texture(limestone,place.xy*.34).rgb*w.z;
	float vein = smoothstep(.34,.82,mineral.r);
	float grit = texture(wash,place.xz*.24 + place.y*vec2(.08,.12)).r;
	vec3 bed = mix(vec3(.128,.150,.130), vec3(.321,.327,.264),
		smoothstep(.06,.55,brush));
	bed *= .92 + .12*mineral.g + .10*grit;
	bed = mix(bed, vec3(.37,.367,.301), vein*.23);
	vec3 moss = vec3(.19,.226,.158);
	bed = mix(bed,moss,smoothstep(.58,.91,n.y)*smoothstep(.30,.67,grit)*.42);
	bed *= mix(vec3(.92), COLOR.rgb*vec3(.88,.94,.91) + vec3(.78), .54);
	float dry = smoothstep(-10.58,-10.26,place.y + .065*(grit-.5));
	bed *= mix(vec3(.65,.74,.73),vec3(1.0),dry);
	float veil = 1.0 - exp(-max(0.0, distance(place,CAMERA_POSITION_WORLD)-38.0)*.007);
	bed = mix(bed,vec3(.91,.85,.69),veil*.66);
	ALBEDO = bed;
	EMISSION = bed*.12;
	ROUGHNESS = .96;
}

void light() {
	float diffuse = smoothstep(-.31,.71,dot(NORMAL,LIGHT));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (.33+.67*diffuse) / PI;
}
