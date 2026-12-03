const vec3 CLOTH_INK_COLOR = vec3(.147, .130, .112);
const vec3 CLOTH_PEN_COLOR = vec3(.105, .082, .065);

vec3 cloth_paper_light(vec3 sun) {
	return safe_normalize(sun + vec3(.24, .56, .64));
}

vec3 cloth_tones(vec3 shadow, vec3 middle, vec3 light, vec2 bands) {
	return mix(mix(shadow, middle, bands.x), light, bands.y);
}

vec3 cloth_paper_marks(float shade, float bend, float seams, float wash, float edge, vec3 form) {
	float width = clamp(1.49*fwidth(shade), .014, .058)*mix(.72, 1., bend);
	float fold = 1.-smoothstep(width*.30, width*1.44, abs(shade+.270));
	float pressure = mix(.53, 1., 1.-smoothstep(.28, .66, wash));
	float line = max(max(seams*.88, fold*bend*.80)*pressure, form.x);
	return vec3(max(edge*.70, line), form.y, .90*form.z);
}

float cloth_brush_edge(float facing, float shadow_band, float wash) {
	float width = .108 + .095*(1.-shadow_band) + .053*(1.-wash);
	return 1.-smoothstep(width*.34, width + min(.095, fwidth(facing)), facing);
}

vec3 cloth_ink_strokes(vec3 position_view, vec3 smooth_normal, float facing, vec3 light_view) {
	// Measure the change in the skinned normals per unit of cloth.
	vec3 px = dFdx(position_view), py = dFdy(position_view);
	float inv_x = inversesqrt(max(dot(px, px), .00000001));
	vec3 x = px * inv_x;
	float xy = dot(py, x);
	vec3 across = py - xy * x;
	float inv_y = inversesqrt(max(dot(across, across), .00000001));
	vec3 y = across * inv_y;
	vec3 nx = dFdx(smooth_normal) * inv_x;
	vec3 ny = (dFdy(smooth_normal) - xy * nx) * inv_y;

	// Positive curvature is a valley. Favor directional folds over rounded bulges.
	float a = -dot(nx, x), b = -dot(ny, y);
	float c = dot(nx, y) + dot(ny, x);
	float gap = length(vec2(a - b, c));
	float valley = .5 * (a + b + gap);
	float turn = .5 * (abs(a + b) + gap);
	float weight = smoothstep(8., 26., gap) * smoothstep(.18, .52, facing);
	vec2 crease = vec2(smoothstep(7., 30., valley), smoothstep(12., 32., turn)) * weight;

	float form_light = dot(smooth_normal, light_view);
	float pixel = fwidth(form_light);
	float width = clamp(2.2*pixel, .020, .112)*mix(.65, 1., crease.y);
	float shadow_edge = 1.-smoothstep(width*.28, width*1.42, abs(form_light+.15));
	float valley_ink = crease.x * (1.-smoothstep(-.40, .35, form_light));
	float ink = max(shadow_edge*crease.y*.91, valley_ink*.84);
	float ridge = crease.y * (1.-.80*crease.x) * smoothstep(.06, .58, form_light);

	// A thin pen stroke follows a strong fold where the light changes plane.
	float pressure = smoothstep(.17, .66, crease.y);
	float pen_width = clamp(1.24*pixel, .019, .089)*mix(.65, 1., pressure);
	float shadow_crease = 1.-smoothstep(pen_width*.30, pen_width*1.35, abs(form_light+.205));
	float lit_crease = 1.-smoothstep(pen_width*.19, pen_width, abs(form_light-.39));
	lit_crease *= .65*smoothstep(.27,.75,crease.y)*(1.-.66*crease.x);
	return vec3(ink, ridge, max(pressure*shadow_crease, lit_crease));
}

// Rotate the smoothed skin normal through the actual change of the fabric's tangent plane.
// Both positions are in view space and include the camera transform.
vec3 cloth_fold_normal(vec3 smooth_normal, vec3 rest, vec3 displaced) {
    vec3 a = safe_normalize(cross(safe_normalize(dFdx(rest)),safe_normalize(dFdy(rest))));
    vec3 b = safe_normalize(cross(safe_normalize(dFdx(displaced)),safe_normalize(dFdy(displaced))));
    vec3 axis = cross(a,b);
    return safe_normalize(smooth_normal+cross(axis,smooth_normal)
                         +cross(axis,cross(axis,smooth_normal))/max(.08,1.+dot(a,b)));
}

vec3 cloth_ink_light(vec3 normal, vec3 sun) {
    float n = dot(normal,normalize(sun));
    float edge = max(.055,min(.18,1.5*fwidth(n)));
    float shadow_edge = smoothstep(-.23-edge,-.23+edge,n);
    float light_edge = smoothstep(.36-edge,.36+edge,n);
    vec3 half_tone = mix(vec3(.54,.63,.66),vec3(.86,.87,.79),shadow_edge);
    return mix(half_tone,vec3(1.24,1.17,1.00),light_edge);
}

vec3 ink_fill(bool srgb) {
    vec3 fill=vec3(.39,.46,.49);
    return srgb ? sqrt(fill) : fill;
}

vec3 ink_key(vec3 normal, vec3 light_dir, vec3 light_color, bool srgb) {
    vec3 tone=cloth_ink_light(normal,light_dir);
    float peak=max(light_color.r,max(light_color.g,light_color.b));
    vec3 tint=mix(vec3(1.),light_color/max(.001,peak),.48);
    return ((srgb?sqrt(tone):tone)-ink_fill(srgb))*tint*min(1.,peak/PI);
}
