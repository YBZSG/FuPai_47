shader_type sky;

global uniform float beat_pulse;

uniform sampler2D cloud_pigment : source_color,repeat_enable,filter_linear_mipmap;
uniform vec3 sun_direction = vec3(.97,.174,-.17);
uniform float clock = 0.;
uniform float night = 0.;
uniform sampler2D far_ridges : source_color, repeat_disable, filter_linear_mipmap;
uniform float ridge_height = 0.;
uniform float ridge_bearing = 0.;
uniform sampler2D chapter_paint : source_color,repeat_disable,filter_linear_mipmap;
uniform float paper_horizon = 0.;
uniform vec2 paint_strip = vec2(.0,.55);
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
	float pulse=1.0+.11*beat_pulse;
	sky+=gold*(.20*exp(-distance*5.)+.16*exp(-distance*17.))*mix(1.,.28,night)*pulse;
	float horiz_len2 = EYEDIR.x*EYEDIR.x + EYEDIR.z*EYEDIR.z;
	float angle = horiz_len2 > 1e-8 ? atan(EYEDIR.x,-EYEDIR.z)/TAU : 0.0;
	vec4 cloud=bank(vec2(angle*3.2+clock*.0007,.86-height*3.1));
	float warmth=.32*exp(-distance*3.5);
	vec3 pigment=mix(cloud.rgb*vec3(.90,.98,1.02),cloud.rgb*vec3(1.09,1.03,.91),warmth);
	pigment=mix(pigment,pigment*vec3(.23,.35,.49),night);
	sky=mix(sky,pigment,cloud.a*.78*smoothstep(-.03,.04,height));
	vec4 high_cloud=bank(vec2(angle*5.1-clock*.00035+.63,1.46-height*3.5));
	sky=mix(sky,high_cloud.rgb*mix(vec3(.97,1.,1.),vec3(.23,.35,.49),night),high_cloud.a*.29*smoothstep(.15,.28,height));
	if(paper_horizon>0.){
		float bearing=mix(paint_strip.x,paint_strip.y,.5+.5*sin(angle*TAU+ridge_bearing*TAU));
		float elevation=asin(clamp(height,-1.,1.));
		vec3 painted=texture(chapter_paint,vec2(bearing,clamp(paper_horizon-elevation*.83,.007,paper_horizon))).rgb;
		sky=mix(painted,sky,.09+.64*smoothstep(.48,.87,height));
	}
	if(ridge_height>0.){
		float ridge_x=1.-abs(fract(angle*2.+ridge_bearing)*2.-1.);
		vec4 ridge=texture(far_ridges,vec2(ridge_x,clamp(.81-height/ridge_height,0.,1.)));
		float density=dot(ridge.rgb,vec3(.27,.56,.17));
		vec3 distant=mix(zenith.rgb*.70,horizon.rgb,.18+.68*density);
		sky=mix(sky,distant,ridge.a*.54);
	}
	float disc=1.-smoothstep(.019,.023,distance);
	vec3 final_sky=mix(sky,mix(vec3(1.65,1.30,.81),vec3(.92,.94,1.04),night),disc*(1.-cloud.a*.53));
	// Subtle TPDF dither to prevent 8-bit sky gradient banding.
	float n1=fract(52.9829189*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))));
	float n2=fract(52.9829189*fract(dot(floor(FRAGCOORD.xy)+vec2(17.,31.),vec2(.06711056,.00583715))));
	COLOR=max(final_sky+vec3((n1-n2)*(1.0/255.0)),vec3(0.0));
}
