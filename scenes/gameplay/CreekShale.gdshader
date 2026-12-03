shader_type spatial;
uniform float light_blend = 0.;
render_mode cull_disabled, specular_disabled;
#include "CreekSideInk.gdshaderinc"
#include "CreekPalette.gdshaderinc"
#include "SurfaceRelief.gdshaderinc"
uniform sampler2D painted : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D shale_relief : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec3 bounds[25];
uniform vec3 foot;
uniform bool bank = false;
uniform float water_level;
uniform vec4 mist : source_color=vec4(.87,.85,.74,1);
varying vec3 stone;
varying vec3 place;
varying vec3 normal3;
void vertex() {
	stone=VERTEX;
	place=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	normal3=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	float x=clamp(.5+stone.x*.41,0.,1.)*24.;
	vec3 stripe=mix(bounds[int(floor(x))],bounds[int(ceil(x))],fract(x));
	float band=clamp(.28+stone.z*.26-stone.y*1.95,.02,.98);
	vec3 wash=texture(painted,bank ? UV : vec2(stripe.x,mix(stripe.y,stripe.z,band))).rgb;
	vec3 surface = normalize(normal3);
	float distance = length(CAMERA_POSITION_WORLD-place);
	vec3 relief_place = place*vec3(.42,.58,.42);
	vec3 relief_dx = dFdx(relief_place);
	vec3 relief_dy = dFdy(relief_place);
	vec3 lit_surface = surface;
	if (distance < 17.) {
		vec3 weights = pow(abs(surface),vec3(4.));
		weights /= dot(weights,vec3(1.));
		vec3 relief = projected_relief(shale_relief, relief_place, relief_dx, relief_dy, surface, weights);
		relief *= .32*(1.-smoothstep(7.,17.,distance));
		lit_surface = normalize(surface+relief);
		vec3 view_relief = mat3(VIEW_MATRIX)*relief;
		NORMAL = normalize(NORMAL+(FRONT_FACING ? view_relief : -view_relief));
	}
	vec2 bands = creek_ink_bands(dot(lit_surface, CREEK_KEY), .075);
	vec3 ink = wash*(creek_ink_palette(bands) + vec3(.19));
	ink*=mix(vec3(.82,.89,.88),vec3(1.,1.,.97),band);
	float shadow=(1.-smoothstep(.14,.78,length((place.xz-foot.xz)*vec2(1.,1.35))))*exp(-max(foot.y-place.y,0.)*1.8);
	ink*=1.-.36*shadow;
	if (!bank) {
		float height = place.y-water_level;
		float side = smoothstep(.08,.55,1.0-abs(surface.y));
		float near_stone = side*(1.0-smoothstep(19.0,40.0,distance));
		float wet = 1.0-smoothstep(.025,.15,height);
		ink *= mix(vec3(1.0),vec3(.68,.84,.81),wet*near_stone);
		float facing = abs(dot(surface, normalize(CAMERA_POSITION_WORLD-place)));
		float lip = 1.-smoothstep(.045, .16+min(.13,fwidth(facing)), facing);
		float paint_press = smoothstep(.06, .31, wash.g);
		ink *= mix(vec3(1.), vec3(.54, .70, .69), lip*paint_press*(1.-smoothstep(17.,32.,distance))*.63);
	}
	float air=creek_veil(distance,place.y);
	ALBEDO=mix(ink,mist.rgb,air*.54);
	EMISSION=ALBEDO*(1.-light_blend*.82);
	ALBEDO*=light_blend;
}
void light(){
	DIFFUSE_LIGHT+=ALBEDO*LIGHT_COLOR*ATTENUATION*(.28+.72*smoothstep(-.12,.30,dot(NORMAL,LIGHT)))/3.14159265;
}
