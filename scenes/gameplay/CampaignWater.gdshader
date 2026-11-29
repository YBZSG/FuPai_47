shader_type spatial;
render_mode unshaded,cull_disabled,world_vertex_coords;
#include "res://scenes/gameplay/InkFields.gdshaderinc"
uniform sampler2D reflection : source_color,filter_linear,repeat_disable;
uniform bool painted_reflection=false;
uniform sampler2D bank_paint : source_color,filter_linear_mipmap,repeat_disable;
uniform sampler2D wash : source_color,filter_linear_mipmap,repeat_enable;
uniform float clock=0.;
uniform bool geometric_waves=false;
uniform vec4 wave_bounds;
uniform bool moonlit=false;
varying vec3 place;
varying vec4 surface_wave;

void vertex() {
	surface_wave = vec4(0.0);
	if (geometric_waves) {
		vec2 p = VERTEX.xz;
		vec4 swell = waterWaveD(p,clock*.50,vec2(.22,1.0),12.4,.139,2.6,0.0);
		swell += waterWaveD(p,clock*.37,vec2(-.55,1.0),8.7,.045,2.6,0.0);
		surface_wave = swell*water_detail_fade(p,wave_bounds,8.0);
		VERTEX.y += surface_wave.x;
	}
	place = VERTEX;
}

void fragment(){
	vec2 p=place.xz;
	float footprint = max(length(dFdx(p)),length(dFdy(p)));
	vec4 waves = surface_wave + waterWaveD(p,clock*.32,vec2(.17,1.0),3.8,.019,2.6,footprint);
	waves += waterWaveD(p,clock*.29,vec2(-.63,1.0),1.53,.004,2.6,footprint);
	vec2 shift = waves.yz*vec2(.045,.063);
	vec3 eye = normalize(CAMERA_POSITION_WORLD-place);
	vec3 normal = normalize(vec3(-waves.y,1.0,-waves.z));
	vec3 reflected_eye = reflect(-eye,normal);
	vec3 mirror;
	if(painted_reflection){
		vec2 uv=vec2(.5+.46*dot(reflected_eye.xz,vec2(-.8,.6)),.56-.48*reflected_eye.y);
		mirror=texture(bank_paint,uv+shift).rgb;
	}else{
		mirror=texture(reflection,clamp(vec2(SCREEN_UV.x,1.-SCREEN_UV.y)+shift,vec2(.002),vec2(.998))).rgb;
	}
	float fresnel = fresnelDielectric(max(dot(normal,eye),0.0),1.0,1.333);
	float fade = 1.0-smoothstep(12.0,68.0,length(CAMERA_POSITION_WORLD-place));
	float crest = ink_band(-waves.w,.10,.052)*fade;
	vec3 water;
	if (moonlit) {
		water = mix(vec3(.033,.051,.093),mirror*vec3(.84,.89,1.0),.50+.24*fresnel);
		water += vec3(.15,.20,.28)*crest*.065;
	} else {
		vec3 refracted = refract(-eye,normal,1.0/1.333);
		float path = (2.6+surface_wave.x)/max(-refracted.y,.25);
		vec2 bed = p + path*refracted.xz;
		vec3 dye = texture(wash,bed*vec2(.024,.043)).rgb;
		vec3 transmission = beerTransmittance(vec3(.25,.095,.075),path);
		vec3 body = mix(vec3(.066,.206,.178),dye*vec3(.56,.68,.66),transmission);
		water = mix(body,mirror,.21+.43*fresnel);
		water = mix(water,vec3(.52,.58,.43),crest*.066);
		float glint = pow(max(0.0,dot(reflected_eye,normalize(vec3(-.62,.34,-.70)))),54.0);
		water += vec3(.24,.17,.087)*glint*(.39+.61*crest);
	}
	ALBEDO=water;
}
