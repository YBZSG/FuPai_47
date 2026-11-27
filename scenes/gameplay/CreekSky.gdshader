shader_type sky;
uniform vec4 horizon : source_color = vec4(.965,.917,.81,1.);
uniform vec4 zenith : source_color = vec4(.77,.80,.76,1.);
uniform vec4 sunshine : source_color = vec4(1.,.91,.66,1.);
uniform float haze_height = .75;
uniform float horizon_start = .01;
uniform vec3 sun_direction = vec3(.23,.135,-1.);
uniform float sun_radius = .035;
uniform sampler2D clouds : source_color,repeat_enable,filter_linear;
uniform float cloud_ink = 0.;
void sky() {
	float h=EYEDIR.y;
	vec3 s=mix(horizon.rgb,zenith.rgb,smoothstep(horizon_start,haze_height,h));
	vec3 sun=normalize(sun_direction);
	float d=length(EYEDIR-sun);
	s=mix(s,sunshine.rgb,.79*(1.-smoothstep(sun_radius-.002,sun_radius+.003,d))+.13*exp(-7.*d));
	if(cloud_ink>.0){
		vec2 uv=vec2(atan(EYEDIR.x,-EYEDIR.z)*.8+.10+TIME*.00025,.68-EYEDIR.y*5.4);
		vec4 veil=texture(clouds,vec2(uv.x,clamp(uv.y,0.,1.)));
		s=mix(s,veil.rgb*.45+horizon.rgb*.30,veil.a*cloud_ink);
	}
	COLOR=s;
}
