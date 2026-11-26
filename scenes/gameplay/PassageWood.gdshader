shader_type spatial;
render_mode unshaded,cull_disabled;
uniform float wet;
uniform int chapter;
uniform sampler2D structure_ink : source_color, filter_linear_mipmap;
varying vec3 block;
void vertex(){ block=VERTEX; }
void fragment(){
	vec3 face=abs(normalize(cross(dFdx(block),dFdy(block))));
	vec2 on_face=face.z>.65 ? block.xy : (face.x>.65 ? block.zy : block.xz);
	vec2 tile=abs(fract(on_face*vec2(.33,.46)) * 2. - 1.);
	vec2 uv=mix(vec2(.568,.127),vec2(.634,.162),tile);
	if(chapter==3) uv=mix(vec2(.123,.608),vec2(.184,.662),tile);
	if(chapter>=4) uv=mix(vec2(.521,.722),vec2(.598,.901),tile);
	vec3 paint=texture(structure_ink,uv).rgb;
	float value=dot(paint,vec3(.27,.61,.12));
	// Reveal through the pigment, then write normal depth for every solid surface.
	if(wet<=0. || (wet<1. && wet<.05+.84*sqrt(value))) discard;
	vec3 ink=OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb,vec3(2.2));
	ALBEDO=mix(ink*(.58+.57*face.y),paint*(.73+.38*face.y),.66);
}
