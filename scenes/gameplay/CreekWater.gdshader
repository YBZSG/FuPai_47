shader_type spatial;
render_mode unshaded, cull_disabled, world_vertex_coords;
#include "res://scenes/gameplay/InkFields.gdshaderinc"
#include "CreekSideInk.gdshaderinc"
global uniform float beat_pulse;
global uniform float fever_blend;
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
uniform vec4 fan_sweep = vec4(0.,0.,-5.,0.);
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
	vec2 offset = waves.yz*vec2(.067,.075)/(1.0+dist*.007);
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
	float angle = safe_atan2(beside_stone.y,beside_stone.x);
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
	float shallow_mask = (1.0 - smoothstep(0.18, 1.65, depth)) * (1.0 - smoothstep(14.0, 44.0, dist));
	float caustic = water_caustics(bed, clock * 0.85, footprint) * shallow_mask;
	vec3 bottom_color = mix(pale.rgb,dye*.94,.53) + vec3(.14,.15,.10) * caustic;
	vec3 transmission = beerTransmittance(vec3(.53,.26,.20),path);
	vec3 deep = jade.rgb*vec3(.64,.59,.61);
	// The stone continues below the waterline and shades the bed beside its foot.
	float stone_foot = (1.-smoothstep(-.06,.45,shore))*(1.-smoothstep(26.,55.,dist));
	bottom_color = mix(bottom_color, deep*vec3(.79,.85,.81), .72*stone_foot);
	vec3 body = mix(deep,bottom_color,transmission);

	float fresnel = fresnelDielectric(max(dot(normal,eye),0.0),1.0,1.333);
	vec3 water = mix(body,reflected,mix(.19,.08,shelves)+.52*fresnel);
	float shaded_bank=(1.-smoothstep(-6.4,-1.8,p.x))*(1.-smoothstep(14.,58.,dist));
	water*=mix(vec3(1.),vec3(.66,.77,.81),shaded_bank*(1.-shelves*.67));
	water = bank_pigment(place,water,.60,CAMERA_POSITION_WORLD.z);
	float near_water = 1.0-smoothstep(17.0,56.0,dist);
	float swell = smoothstep(.24,.77,.5+.5*cos(p.x*.81+p.y*.24));
	float crest = ink_band(-waves.w,.163,.068)*near_water*swell;
	water = mix(water,silk.rgb,crest*.12);
	// Broad, broken strokes move downstream in world space. Their fine edge
	// softens into the painted paper before the distant water meets the banks.
	float current_line = p.y*1.36 + .19*p.x + .26*sin(p.x*.82) - clock*.51;
	float stroke = .5 + .5*cos(current_line);
	float stroke_width = clamp(fwidth(stroke), .035, .20);
	float ink_stroke = smoothstep(.86-stroke_width, .94+stroke_width, stroke);
	float broken_end = smoothstep(.40, .73, .5+.5*sin(p.x*.73 + p.y*.32 + dye.g*2.2));
	float dry_stroke = ink_stroke * broken_end * near_water * (1.-shelves*.75);
	water = mix(water, silk.rgb, dry_stroke*.26);
	float sunlight = clamp(dot(ray,safe_normalize(sun_direction)),0.0,1.0);
	float glint = pow(sunlight,36.0);
	// A broken path of light runs through the bend toward the sunlit shoulder.
	float lit_axis=.64+.28*sun_direction.x*(-p.y-21.)+.07*CAMERA_POSITION_WORLD.x;
	float cross_light=abs(p.x-lit_axis+waves.y*2.5+.19*sin(p.y*1.8));
	float light_path=(1.-smoothstep(.22,1.47,cross_light))*smoothstep(-2.,7.,-p.y)*(1.-smoothstep(59.,79.,-p.y));
	float flecks=smoothstep(.43,.84,.5+.5*sin(p.y*2.65+p.x*.42-clock*1.28+waves.x*16.));
	vec3 glint_tint=mix(vec3(.33,.24,.102),vec3(.45,.294,.086),fever_blend*.72);
	water += glint_tint*(.38*glint+light_path*(.065+(.57+.11*beat_pulse)*flecks)*mix(1.,.36,shelves));
	float lip = abs(shore-.033-waves.x*.47);
	float foam = 1.0-smoothstep(.012,.073+min(.049,footprint*.34),lip);
	float flow = .36+.64*smoothstep(-.43,.61,sin(angle*2.0+clock*1.25+float(idx)*1.7));
	water = mix(water,silk.rgb,foam*flow*near_water*.15);
	float age=clock-hit.z;
	if (age>=0. && age<.68) {
		// Disney-style asymmetric impact expansion: crisp leading ring + trailing echo ring.
		float u = age / .68;
		float ease_out = 1.0 - pow(1.0 - u, 2.4);
		float energy = 1.0 + .82 * hit.w;
		float pulse_radius = .44 + (1.18 * energy) * ease_out;
		vec2 d = p - hit.xy;
		float radial_dist = length(d * vec2(1., 1.12));
		float pulse_angle = safe_atan2(d.y, d.x);
		float broken = smoothstep(-.55, .58, sin(pulse_angle * 3.0 + waves.x * 25.0));
		float ring1 = 1.0 - smoothstep(.016, .064 + footprint * .25, abs(radial_dist - pulse_radius - waves.x));
		float fade1 = pow(1.0 - u, 1.35);
		float echo_u = clamp((age - .07) / .61, 0.0, 1.0);
		float echo_radius = .36 + (.78 * energy) * (1.0 - pow(1.0 - echo_u, 2.0));
		float ring2 = (1.0 - smoothstep(.014, .052 + footprint * .25, abs(radial_dist - echo_radius - waves.x * .6))) * step(.07, age) * (1.0 - echo_u) * .52;
		float splash_glow = (ring1 * fade1 + ring2) * broken;
		water = mix(water, silk.rgb, clamp(splash_glow, 0.0, 1.0));
	}
	float gust_age = clock-fan_sweep.z-.055;
	if (gust_age>=0. && gust_age<.58) {
		float gust = gust_age/.58;
		vec2 toward = vec2(cos(fan_sweep.w),sin(fan_sweep.w));
		vec2 sweep_origin = fan_sweep.xy+toward*(.18+.65*gust);
		vec2 delta = p-sweep_origin;
		float ahead = dot(delta,toward);
		float across = dot(delta,vec2(-toward.y,toward.x));
		float elliptical = length(vec2(ahead,across*.69));
		float reach = .29+1.54*(1.-pow(1.-gust,2.2));
		float width = .048+min(.09,footprint*.45);
		float leading = 1.-smoothstep(.015,width,abs(elliptical-reach));
		float echo = 1.-smoothstep(.016,width*.87,abs(elliptical-reach+.20));
		float arc = smoothstep(.06,.57,ahead/max(.3,elliptical));
		float taper = smoothstep(0.,.13,gust)*(1.-smoothstep(.29,1.,gust));
		water = mix(water,silk.rgb,arc*taper*(.88*leading+.37*echo));
	}
	ALBEDO = dither_tpdf(water, FRAGCOORD.xy);
}
