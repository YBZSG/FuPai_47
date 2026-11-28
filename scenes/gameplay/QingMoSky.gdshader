shader_type sky;

uniform sampler2D cloud_pigment : source_color,repeat_enable,filter_linear_mipmap;
uniform vec3 sun_direction = vec3(.97,.174,-.17);
uniform float clock = 0.;
uniform float night = 0.;
uniform sampler2D far_ridges : source_color, repeat_disable, filter_linear_mipmap;
uniform float ridge_height = 0.;
uniform float ridge_bearing = 0.;
uniform vec4 horizon : source_color = vec4(.94,.87,.70,1.);
uniform vec4 zenith : source_color = vec4(.52,.68,.70,1.);

vec4 bank(vec2 uv){
	vec2 mirrored=vec2(1.-abs(fract(uv.x*.5)*2.-1.),clamp(uv.y,0.,1.));
	return texture(cloud_pigment,mirrored);
}
void sky(){
	float height=EYEDIR.y;
	vec3 sun=normalize(sun_direction);
	float distance=length(EYEDIR-sun);
	vec3 sky=mix(horizon.rgb,zenith.rgb,smoothstep(-.035,.48,height));
	vec3 gold=mix(vec3(1.,.77,.40),vec3(.52,.68,.83),night);
	sky+=gold*(.20*exp(-distance*5.)+.16*exp(-distance*17.))*mix(1.,.25,night);
	float angle=atan(EYEDIR.x,-EYEDIR.z)/TAU;
	vec4 cloud=bank(vec2(angle*3.2+clock*.0007,.86-height*3.1));
	float warmth=.32*exp(-distance*3.5);
	vec3 pigment=mix(cloud.rgb*vec3(.90,.98,1.02),cloud.rgb*vec3(1.09,1.03,.91),warmth);
	pigment=mix(pigment,pigment*vec3(.23,.35,.49),night);
	sky=mix(sky,pigment,cloud.a*.78*smoothstep(-.03,.04,height));
	vec4 high_cloud=bank(vec2(angle*5.1-clock*.00035+.63,1.46-height*3.5));
	sky=mix(sky,high_cloud.rgb*mix(vec3(.97,1.,1.),vec3(.23,.35,.49),night),high_cloud.a*.29*smoothstep(.15,.28,height));
	float disc=1.-smoothstep(.024,.029,distance);
	float veil=1.-cloud.a*.65;
	sky=mix(sky,mix(vec3(2.0,1.55,.88),vec3(.85,1.05,1.18),night),disc*veil);
	if(ridge_height>0.){
		float bearing=1.-abs(fract(angle*2.+ridge_bearing)*2.-1.);
		vec4 ridge=texture(far_ridges,vec2(bearing,clamp(.81-height/ridge_height,0.,1.)));
		vec3 ink=mix(ridge.rgb*vec3(.92,1.,.96),ridge.rgb*vec3(.17,.26,.39),night);
		sky=mix(sky,mix(ink,horizon.rgb,.22),ridge.a*.87);
	}
	COLOR=sky;
}
