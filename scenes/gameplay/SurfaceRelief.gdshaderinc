// Explicit gradients keep the mip level stable where the distance fade skips samples.
vec3 projected_relief(sampler2D normal_map, vec3 p, vec3 dx, vec3 dy, vec3 n, vec3 weights) {
	vec2 x = (textureGrad(normal_map,p.zy,dx.zy,dy.zy).rg*2.-1.)*vec2(1.,-1.);
	vec2 y = (textureGrad(normal_map,p.xz,dx.xz,dy.xz).rg*2.-1.)*vec2(1.,-1.);
	vec2 z = (textureGrad(normal_map,p.xy,dx.xy,dy.xy).rg*2.-1.)*vec2(1.,-1.);
	vec3 offset = vec3(0.,x.y,x.x)*weights.x + vec3(y.x,0.,y.y)*weights.y + vec3(z.x,z.y,0.)*weights.z;
	return offset - n*dot(n,offset);
}
