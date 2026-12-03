// Lamp positions and throw come from the night set, shared by paving and cloth.
float lantern_wash(vec3 place, vec3 normal, vec4 lamp) {
	vec3 delta=lamp.xyz-place;
	float range=lamp.w*(lamp.w<3.0 ? 3.18 : 1.52);
	float radial=(dot(delta.xz,delta.xz)+.31*delta.y*delta.y)/(range*range);
	float pool=1.-smoothstep(.06,1.,radial);
	float facing=dot(normal,safe_normalize(delta));
	float upwards=smoothstep(.06,.65,delta.y)*max(normal.y,0.);
	float lit=mix(.23+.77*smoothstep(-.22,.70,facing),.91,upwards);
	return pool*lit;
}

vec3 lantern_cloth_tint(vec3 place, vec3 normal, vec4 lamp, vec4 fill, bool srgb) {
	vec3 tint = vec3(.42,.56,.76);
	if (lamp.w > 0.) {
		float pool = lantern_wash(place, normal, lamp);
		if (fill.w > 0.) {
			pool = max(pool, lantern_wash(place, normal, fill));
		}
		tint = mix(tint, vec3(1.48,1.02,.67), pool);
	}
	return srgb ? sqrt(tint) : tint;
}
