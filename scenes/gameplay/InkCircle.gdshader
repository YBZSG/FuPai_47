shader_type canvas_item;
uniform vec4 pigment : source_color = vec4(0.63, 0.20, 0.15, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	vec4 brush = texture(TEXTURE, UV);
	vec2 p = UV - vec2(0.5);
	float radians = dot(p,p) > .000001 ? atan(p.y,p.x) : 0.0;
	float angle = fract(radians / TAU + .25);
	float feather = max(.007,.40*max(fwidth(UV.x),fwidth(UV.y)));
	float written = 1.0 - smoothstep(progress-feather,progress+feather,angle);
	written = mix(written*step(.001,progress),1.0,step(1.0,progress));
	COLOR = vec4(pigment.rgb, brush.a * written * COLOR.a);
}
