shader_type spatial;
render_mode unshaded, cull_disabled;

// UVs wrap the painted garment from seam to seam, and run cuff to shoulder.
// Unwrapped elements (face, steel, fan ribs) retain their hand-set ink values.
uniform sampler2D wash : repeat_disable, filter_linear_mipmap_anisotropic;
uniform float leaving = 1.0;
instance uniform bool folding_fan = false;
varying vec3 normal_world;
varying vec3 sheet;

void vertex() {
	normal_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	sheet = VERTEX;
}

void fragment() {
	if (leaving<1.) {
		float front = mix(-.21,1.21,leaving);
		float position_on_paper = (1.-SCREEN_UV.x)*.69+SCREEN_UV.y*.31;
		float opacity = 1.-smoothstep(front-.21,front+.21,position_on_paper);
		float stipple = fract(52.9829189*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))));
		if (stipple>=opacity) { discard; }
	}
	float garment = step(.001,abs(UV.y));
	vec2 paper = vec2(1.-abs(fract(UV.x*1.5)*2.-1.),clamp(UV.y,.025,.975));
	float value = texture(wash,paper).r;
	float pooled_ink = 1.-smoothstep(.18,.39,value);
	float loaded = smoothstep(.39,.58,value);
	vec3 base = COLOR.rgb;
	float light = dot(normalize(normal_world),normalize(vec3(.48,.84,-.28)));
	// Ink stays matte across a turning sleeve. The broad mark has priority
	// over the small changes of surface normal around a fold.
	float shadow = 1.-smoothstep(-.28,.08,light+.24*(value-.38));
	float seam = (1.-smoothstep(.035,.10,min(fract(UV.x),1.-fract(UV.x))))*smoothstep(.08,.35,UV.y);
	float dye = mix(1.,1.04-.55*pooled_ink+.07*loaded-.12*seam,garment);
	vec3 color = base*dye*mix(vec3(1.01,1.01,.98),vec3(.81,.85,.82),shadow);
	float edge = 1.-smoothstep(.035,.13+.055*pooled_ink,abs(dot(normalize(NORMAL),VIEW)));
	float charcoal=1.-smoothstep(.018,.075,max(base.r,max(base.g,base.b)));
	ALBEDO = mix(color,color*vec3(.32,.39,.37),max(edge*garment,.62*charcoal));
	if (folding_fan) {
		float original = dot(base,vec3(.28,.59,.13));
		float leaf = smoothstep(.14,.36,original);
		float wash_line = texture(wash,clamp(vec2(.52+sheet.y,1.+sheet.z*1.6),.01,.99)).r;
		vec3 silk = mix(vec3(.32,.335,.277),vec3(.58,.60,.51),smoothstep(.23,.72,wash_line));
		ALBEDO = mix(vec3(.034,.038,.032),silk,leaf)*mix(.89,1.,1.-shadow);
	}
}
