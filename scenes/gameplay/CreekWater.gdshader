shader_type spatial;
render_mode unshaded, cull_disabled;
#include "CreekSideInk.gdshaderinc"
uniform sampler2D pigment : source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D reflection : source_color,filter_linear, repeat_disable;
uniform vec4 jade : source_color = vec4(.43,.62,.59,1.);
uniform vec4 pale : source_color = vec4(.85,.85,.72,1.);
uniform vec4 silk : source_color = vec4(.93,.90,.77,1.);
uniform float clock = 0.;
uniform vec4 hit = vec4(0.,0.,-5.,0.);
uniform vec3 stones[17];
varying vec3 place;
void vertex() { place=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*4375.5453);}
float noise2(vec2 p){
	vec2 f=fract(p); f=f*f*(3.-2.*f);
	vec2 i=floor(p);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
void fragment() {
	vec2 p=place.xz;
	float dist=length(CAMERA_POSITION_WORLD-place);
	float w=noise2(vec2(p.x*.27,p.y*2.3+clock*.31));
	float streak=noise2(vec2(p.x*.36+w*.56,p.y*3.8-clock*.42));
	vec2 offset=vec2(.002*(w-.5),.006*(streak-.5))/(1.+dist*.007);
	vec3 reflected=texture(reflection,clamp(vec2(SCREEN_UV.x,1.-SCREEN_UV.y)+offset,vec2(.002),vec2(.998))).rgb;
	float sky=1.-abs(normalize(CAMERA_POSITION_WORLD-place).y);
	vec2 wash_uv=vec2(p.x*.038+p.y*.002,p.y*.048+clock*.0023)+vec2(.31,.19);
	wash_uv=1.-abs(fract(wash_uv*.5)*2.-1.);
	vec3 dye=texture(pigment,wash_uv).rgb;
	vec3 water=mix(dye*vec3(.87,.99,.94),pale.rgb,.08+.21*smoothstep(23.,90.,dist));
	water=mix(water,reflected,.20+.32*sky*sky);
	water=bank_pigment(place,water,.60,CAMERA_POSITION_WORLD.z);
	float brush=smoothstep(.74,.92,streak)*(1.-smoothstep(25.,67.,dist));
	water=mix(water,silk.rgb,brush*.16);
	int idx=clamp(int(round(-p.y/3.90)),0,16);
	vec2 delta=p-stones[idx].xz;
	float wake=length(delta*vec2(.91,1.30))+.11*(w-.5);
	float line=1.-smoothstep(.015,.056,abs(wake-(1.08+.035*sin(clock*2.+float(idx)))));
	water=mix(water,silk.rgb,line*(.2+.29*streak));
	float age=clock-hit.z;
	if (age>=0. && age<.61) {
		float radius=.48+(1.10+.80*hit.w)*sqrt(age/.61);
		vec2 d=p-hit.xy;
		float ring=abs(length(d*vec2(1.,1.12))-radius-.035*(w-.5));
		float broken=smoothstep(-.55,.58,sin(atan(d.y,d.x)*3.+w*3.));
		water=mix(water,silk.rgb,(1.-smoothstep(.018,.068,ring))*(1.-age/.61)*broken);
	}
	ALBEDO=water;
}
