shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform sampler2D brush : filter_linear_mipmap, repeat_disable;

void fragment(){
	float coverage=texture(brush,vec2(.04+.94*(1.-UV.x),.20+.70*UV.y)).a;
	ALBEDO=COLOR.rgb;
	ALPHA=COLOR.a*coverage;
}
