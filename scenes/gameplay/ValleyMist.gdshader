shader_type fog;

uniform float density = .025;
uniform float clock = 0.;
uniform vec4 pigment : source_color = vec4(.80,.86,.80,1.);

void fog(){
	vec3 local=abs(UVW*2.-1.);
	float border=(1.-smoothstep(.50,1.,local.x))*(1.-smoothstep(.35,1.,local.z));
	float layer=(1.-smoothstep(.20,1.,local.y));
	// Broad, slowly drifting veils, without high-frequency particles.
	float drift=.78+.13*sin(WORLD_POSITION.x*.15+WORLD_POSITION.z*.11+clock*.09)
		+.09*sin(WORLD_POSITION.z*.23-clock*.07);
	DENSITY=density*border*layer*drift;
	ALBEDO=pigment.rgb;
}
