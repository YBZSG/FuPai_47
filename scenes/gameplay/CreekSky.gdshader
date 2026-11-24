shader_type sky;
uniform vec4 horizon : source_color = vec4(.965,.917,.81,1.);
uniform vec4 zenith : source_color = vec4(.77,.80,.76,1.);
uniform vec4 sunshine : source_color = vec4(1.,.91,.66,1.);
void sky() {
	float h=max(0.,EYEDIR.y);
	vec3 s=mix(horizon.rgb,zenith.rgb,smoothstep(.01,.75,h));
	vec3 sun=normalize(vec3(.23,.135,-1.));
	float d=length(EYEDIR-sun);
	s=mix(s,sunshine.rgb,.79*(1.-smoothstep(.033,.038,d))+.13*exp(-7.*d));
	COLOR=s;
}
