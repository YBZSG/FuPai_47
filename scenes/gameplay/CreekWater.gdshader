shader_type spatial;
render_mode unshaded, cull_disabled, world_vertex_coords;
#include "res://scenes/gameplay/InkFields.gdshaderinc"
#include "CreekSideInk.gdshaderinc"
uniform sampler2D pigment : source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D reflection : source_color,filter_linear, repeat_disable;
uniform bool painted_reflection = false;
uniform sampler2D reflected_banks : source_color,filter_linear,repeat_disable;
uniform vec2 reflection_interval;
uniform vec4 jade : source_color = vec4(.415,.593,.565,1.);
uniform vec4 pale : source_color = vec4(.85,.85,.72,1.);
uniform vec4 silk : source_color = vec4(.93,.90,.77,1.);
uniform vec3 sun_direction;
uniform float clock = 0.;
uniform bool geometric_waves = false;
uniform vec4 wave_bounds;
uniform vec4 hit = vec4(0.,0.,-5.,0.);
uniform vec3 stones[17];
const int WATERLINE_SAMPLES = 24;
uniform float waterline_radii[408];
varying vec3 place;
varying vec4 surface_wave;

void vertex() {
	surface_wave = vec4(0.0);
	if (geometric_waves) {
		vec2 p = VERTEX.xz;
		int idx = clamp(int(round(-p.y/3.90)),0,16);
		// 石脚和两岸保持平缓，让网格起伏集中在溪道里。
		float clear_of_stone = smoothstep(1.52,1.92,length(p-stones[idx].xz));
		float channel = 1.0-smoothstep(3.7,5.8,abs(p.x));
		float banks = smoothstep(-72.0,-63.0,p.y)*(1.0-smoothstep(.5,9.0,p.y));
		float envelope = clear_of_stone*channel*banks*water_detail_fade(p,wave_bounds,2.0);
		vec4 swell = waterWaveD(p,clock*.49,vec2(.23,-1.0),5.6,.092,1.35,0.0);
		swell += waterWaveD(p,clock*.37,vec2(-.64,-1.0),3.8,.035,1.35,0.0);
		surface_wave = swell*envelope;
		VERTEX.y += surface_wave.x;
	}
	place = VERTEX;
}

vec4 bank_frame(float frame,vec2 uv) {
	vec2 tile=vec2(mod(frame,8.),floor(frame/8.));
	return texture(reflected_banks,(tile+uv)/vec2(8.,4.));
}
void fragment() {
	vec2 p=place.xz;
	vec3 eye_delta=CAMERA_POSITION_WORLD-place;
	float dist=length(eye_delta);
	vec3 eye=eye_delta/max(dist,.001);
	float footprint = max(length(dFdx(p)),length(dFdy(p)));
	vec4 waves = surface_wave + waterWaveD(p,clock*.40,vec2(.31,1.0),2.9,.020,1.35,footprint);
	waves += waterWaveD(p,clock*.34,vec2(-.47,1.0),1.13,.006,1.35,footprint);
	vec3 normal = normalize(vec3(-waves.y,1.0,-waves.z));
	vec3 ray = reflect(-eye,normal);
	vec2 offset = waves.yz*vec2(.050,.058)/(1.0+dist*.007);
	vec3 reflected;
	if (painted_reflection) {
		vec2 bank_uv=vec2(.5+.45*dot(ray.xz,vec2(.6,-.8)),.53-.49*ray.y);
		reflected=texture(side_paint,bank_uv+offset).rgb;
		// The mirror exposures are painted onto the water in world coordinates.
		vec2 uv=vec2((p.x+40.)/64.,(18.-p.y)/128.)+offset*vec2(.55,.34);
		float frame=31.*clamp((clock-reflection_interval.x)/(reflection_interval.y-reflection_interval.x),0.,1.);
		vec2 inset=.5/vec2(256.,512.);
		vec2 cell=clamp(uv,inset,1.-inset);
		vec4 a=bank_frame(floor(frame),cell);
		vec4 b=bank_frame(min(floor(frame)+1.,31.),cell);
		float inside=smoothstep(0.,.018,min(min(uv.x,uv.y),min(1.-uv.x,1.-uv.y)));
		reflected=mix(mix(reflected,a.rgb,a.a*inside),mix(reflected,b.rgb,b.a*inside),fract(frame));
	} else {
		reflected=texture(reflection,clamp(vec2(SCREEN_UV.x,1.-SCREEN_UV.y)+offset,vec2(.002),vec2(.998))).rgb;
	}
	int idx = clamp(int(round(-p.y/3.90)),0,16);
	vec2 beside_stone = p-stones[idx].xz;
	float angle = atan(beside_stone.y,beside_stone.x+.00001);
	float radial = fract(angle/TAU)*float(WATERLINE_SAMPLES);
	int sample = int(radial);
	int offset_idx = idx*WATERLINE_SAMPLES;
	float radius = mix(waterline_radii[offset_idx+sample],
		waterline_radii[offset_idx+(sample+1)%WATERLINE_SAMPLES],fract(radial));
	float shore = length(beside_stone)-radius;
	float shelves = 1.0-smoothstep(.065,.80,shore);
	float bank = smoothstep(4.8,13.2,abs(p.x));
	float depth = mix(2.15,.24,max(shelves,.80*bank)) + surface_wave.x;
	// 以踏石和岸坡估计水深，沿折射方向取现有河床画。
	vec3 refracted = refract(-eye,normal,1.0/1.333);
	float path = depth / max(-refracted.y,.25);
	vec2 bed = p + refracted.xz*path;
	vec2 wash_uv = bed*vec2(.038,.048)+vec2(.31,.19);
	wash_uv = 1.0-abs(fract(wash_uv*.5)*2.0-1.0);
	vec3 dye = texture(pigment,wash_uv).rgb;
	vec3 bottom_color = mix(pale.rgb,dye*.94,.53);
	vec3 transmission = beerTransmittance(vec3(.29,.105,.076),path);
	vec3 body = mix(jade.rgb,bottom_color,transmission);

	float fresnel = fresnelDielectric(max(dot(normal,eye),0.0),1.0,1.333);
	vec3 water = mix(body,reflected,.17+.58*fresnel);
	water = bank_pigment(place,water,.60,CAMERA_POSITION_WORLD.z);
	float near_water = 1.0-smoothstep(17.0,56.0,dist);
	float swell = smoothstep(.24,.77,.5+.5*cos(p.x*.81+p.y*.24));
	float crest = ink_band(-waves.w,.163,.068)*near_water*swell;
	water = mix(water,silk.rgb,crest*.12);
	float sunlight = max(0.0,dot(ray,sun_direction));
	float glint = pow(sunlight,34.0);
	water += vec3(.20,.156,.082)*(glint*(.43+.57*crest)+.24*pow(sunlight,5.0));
	float lip = abs(shore-.033-waves.x*.47);
	float foam = 1.0-smoothstep(.012,.073+min(.049,footprint*.34),lip);
	float flow = .36+.64*smoothstep(-.43,.61,sin(angle*2.0+clock*1.25+float(idx)*1.7));
	water = mix(water,silk.rgb,foam*flow*near_water*.55);
	float age=clock-hit.z;
	if (age>=0. && age<.61) {
		float pulse_radius=.48+(1.10+.80*hit.w)*sqrt(age/.61);
		vec2 d=p-hit.xy;
		float ring=abs(length(d*vec2(1.,1.12))-pulse_radius-waves.x);
		float pulse_angle=dot(d,d)>.0001 ? atan(d.y,d.x) : 0.0;
		float broken=smoothstep(-.55,.58,sin(pulse_angle*3.+waves.x*25.));
		water=mix(water,silk.rgb,(1.-smoothstep(.018,.068,ring))*(1.-age/.61)*broken);
	}
	ALBEDO=water;
}
