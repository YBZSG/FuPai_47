shader_type fog;

global uniform float beat_pulse;

uniform float density = .025;
uniform float clock = 0.;
uniform vec4 pigment : source_color = vec4(.80,.86,.80,1.);

void fog(){
	vec3 local=abs(UVW*2.-1.);
	float border=(1.-smoothstep(.50,1.,local.x))*(1.-smoothstep(.35,1.,local.z));
	float layer=(1.-smoothstep(.20,1.,local.y));
	// Broad, slowly drifting ink-cloud veils with subtle rhythmic breath.
	float drift=.76+.13*sin(WORLD_POSITION.x*.15+WORLD_POSITION.z*.11+clock*.09)
		+.09*sin(WORLD_POSITION.z*.23-clock*.07)
		+.05*cos(WORLD_POSITION.x*.29-WORLD_POSITION.z*.19+clock*.05);
	DENSITY=density*border*layer*drift*(1.0+.08*beat_pulse);
	ALBEDO=pigment.rgb;
}
