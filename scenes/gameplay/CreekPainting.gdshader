shader_type canvas_item;
render_mode unshaded;
uniform float clock;
uniform float takeover = 1.0;
uniform vec3 roof_and_shore;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec2 uv = UV;
	float water = smoothstep(.595,.72,uv.y);
	uv.x += water*(.00095*sin(uv.y*66.-clock*1.7)+.00052*sin(uv.x*17.+uv.y*101.+clock));
	vec3 paint = texture(TEXTURE,uv).rgb;
	// Carry a little of the celadon water and cool ink of the modeled river into the silk.
	paint *= mix(vec3(.955,.978,.99),vec3(.84,.955,.985),water);
	// Keep the two roof silhouettes under the same fold of mist during the wipe.
	float pavilion_height = roof_and_shore.z-roof_and_shore.y;
	vec2 center = roof_and_shore.xy+vec2(0.,pavilion_height*.40);
	float pavilion = 1.-smoothstep(.69,1.4,length((SCREEN_UV-center)/vec2(.128,pavilion_height*.82)));
	float diagonal = .70*SCREEN_UV.y+.30*(1.-SCREEN_UV.x)+.024*sin(SCREEN_UV.x*9.);
	float roof_edge = .70*center.y+.30*(1.-center.x);
	float paper_edge = mix(diagonal,roof_edge,pavilion*.72);
	float front = mix(-.14,1.14,takeover);
	float feather = mix(.115,.080,pavilion);
	float coverage = 1.-smoothstep(front-feather,front+feather,paper_edge);
	float mist = 4.*coverage*(1.-coverage)*(.15+.55*pavilion);
	float opacity = mist+coverage*(1.-mist);
	vec3 washed = mix(paint,vec3(.83,.785,.675),mist/max(.001,opacity));
	COLOR = vec4(washed,tint.a*opacity);
}
