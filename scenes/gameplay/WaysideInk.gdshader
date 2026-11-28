shader_type canvas_item;
render_mode unshaded;

uniform vec4 air : source_color = vec4(.73,.72,.62,1.);
uniform float wash = .26;
varying vec4 dye;

void vertex() { dye = COLOR; }
void fragment() {
	vec4 pigment = texture(TEXTURE,UV);
	vec3 color = pigment.rgb * dye.rgb;
	float value = dot(color,vec3(.24,.61,.15));
	float lantern = smoothstep(.16,.40,pigment.r-pigment.b)*smoothstep(.54,.88,pigment.r);
	color = mix(color,air.rgb,wash*(1.-.40*value)*(1.-.70*lantern));
	COLOR = vec4(color,pigment.a*dye.a);
}
