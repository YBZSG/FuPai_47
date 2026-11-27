uniform vec3 ground_grid;
uniform sampler2D ground_cells : filter_nearest, repeat_disable;
uniform sampler2D ground_faces : filter_nearest, repeat_disable;

float creek_hem_lift(vec3 point) {
	const float clearance = .005;
	ivec2 tile = ivec2(floor((point.xz-ground_grid.xy)*ground_grid.z));
	ivec2 size = textureSize(ground_cells,0);
	if (any(lessThan(tile,ivec2(0))) || any(greaterThanEqual(tile,size))) { return 0.; }
	vec3 cell = texelFetch(ground_cells,tile,0).xyz;
	if (cell.y<.5 || point.y>=cell.z+clearance) { return 0.; }
	int width = textureSize(ground_faces,0).x;
	float support = point.y;
	for (int i=0; i<int(cell.y); i++) {
		int index = int(cell.x)+3*i;
		ivec2 at = ivec2(index%width,index/width);
		vec3 a = texelFetch(ground_faces,at,0).xyz;
		vec3 b = texelFetch(ground_faces,at+ivec2(1,0),0).xyz;
		vec3 c = texelFetch(ground_faces,at+ivec2(2,0),0).xyz;
		vec2 delta = point.xz-a.xy;
		vec2 uv = vec2(dot(delta,b.xy),dot(delta,c.xy));
		if (min(uv.x,uv.y)>=-.00001 && uv.x+uv.y<=1.00001) {
			support = max(support,a.z+dot(uv,vec2(b.z,c.z))+clearance);
		}
	}
	return support-point.y;
}
