// Reference camera in the 65.8 s overpaint. Pigment is fixed to the world;
// the camera may turn and the reflected shore uses the same coordinates.
uniform sampler2D side_paint : source_color,filter_linear_mipmap,repeat_disable;

// The high key is on the sunward bank; pale pigment collects low in the distance.
const vec3 CREEK_KEY = vec3(.455,.570,-.684);

float creek_veil(float distance_to_eye, float height) {
	float distance_wash = smoothstep(13., 86., distance_to_eye);
	float low_mist = (1.-smoothstep(1., 11.7, height))*smoothstep(15., 48., distance_to_eye);
	return distance_wash*.58 + low_mist*.32;
}
vec3 bank_pigment(vec3 point,vec3 base,float strength,float camera_z) {
	vec3 r=point-vec3(9.50,4.932,-73.195);
	float depth=dot(r,vec3(-.994274,-.106835,-.002488));
	vec2 film=vec2(dot(r,vec3(.002502,0.,-.999997)),-dot(r,vec3(-.106834,.994277,-.000267)));
	vec2 uv=.5+film/(2.*max(.1,depth)*vec2(1.535,.863));
	vec2 border=min(uv,1.-uv);
	float inside=smoothstep(0.,.095,min(border.x,border.y))*smoothstep(2.,9.,depth);
	// Keep a painted second roof from appearing on the ridge behind the real posts during the turn.
	vec2 pavilion=abs(uv-vec2(.535,.49))/vec2(.056,.094);
	inside*=smoothstep(.93,1.22,max(pavilion.x,pavilion.y));
	float approach=smoothstep(46.,63.,-camera_z);
	return mix(base,texture(side_paint,uv).rgb,inside*strength*approach);
}
