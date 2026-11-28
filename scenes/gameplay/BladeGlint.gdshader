shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

float glint_ray(vec2 p, vec2 axis, float length, float width) {
	float tip = abs(dot(p,axis))/length;
	float edge = abs(dot(p,vec2(-axis.y,axis.x)))/width + tip;
	return 1.0-smoothstep(1.0-fwidth(edge),1.0+fwidth(edge),edge);
}
void fragment(){
	vec2 p=UV-.5;
	float long_ray=glint_ray(p,vec2(.83,-.558),.48,.027);
	float cross_ray=glint_ray(p,vec2(.40,.9165),.26,.022);
	float core=1.-smoothstep(.005,.076,length(p));
	ALBEDO=mix(vec3(.98,.61,.22),vec3(1.,.97,.78),core);
	ALPHA=max(max(long_ray,cross_ray),core);
}
