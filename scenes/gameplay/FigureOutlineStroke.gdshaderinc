uniform float outline_width = 1.65;
uniform vec4 outline_ink : source_color = vec4(.106,.078,.060,.88);

vec4 figure_outline_clip(vec3 point, vec3 normal, mat4 model_view, mat3 normal_view,
		mat4 projection, vec2 viewport, float weight) {
	vec4 view_point = model_view*vec4(point,1.);
	vec4 clip = projection*view_point;
	if (clip.w <= .001) {
		return clip;
	}

	// Project the normal in pixels so the stroke stays even on wide viewports.
	vec3 n = normalize(normal_view*normal);
	vec4 tangent = projection*vec4(n,0.);
	vec2 direction = (tangent.xy-clip.xy*tangent.w/clip.w)*viewport;
	float pixels_per_metre = .5*viewport.y*abs(projection[1].y)/clip.w;
	float pressure = .90 + .20*(1.-max(0.,n.y)) + .085*sin(dot(point,vec3(8.4,10.5,7.7)));
	float width = outline_width * pressure * weight * (viewport.y/720.)
		* mix(.57,1.,smoothstep(40.,145.,pixels_per_metre));
	clip.xy += (direction/max(length(direction),.001))*(2.*width/viewport)*clip.w;

	// Keep both open cloth panels and adjoining parts behind their painted face.
	vec4 behind = projection*(view_point-vec4(0.,0.,.007,0.));
	clip.z = behind.z*clip.w/behind.w;
	return clip;
}
