shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D embers : source_color, filter_linear_mipmap, repeat_disable;
varying float fireside;

void vertex() {
	fireside = (MODEL_MATRIX * vec4(VERTEX, 1.)).x * .27;
}

void fragment() {
	float lift = smoothstep(.12, .84, 1. - UV.y);
	vec2 brush = UV;
	brush.x -= lift * (.012 * sin(TIME * .83 + fireside) + .008 * sin(TIME * 1.41 + UV.y * 6.));
	vec4 paint = texture(embers, brush);
	float glow = smoothstep(.06, .37, paint.r - paint.b);
	ALBEDO = mix(paint.rgb * vec3(.68,.81,.92), paint.rgb * vec3(1.12,.97,.80), glow);
	EMISSION = glow * paint.rgb * (.40 + .09 * sin(TIME * 3.4 + fireside));
	ALPHA = paint.a * mix(.78, 1., glow);
}
