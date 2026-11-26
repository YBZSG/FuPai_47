shader_type canvas_item;
render_mode unshaded;
uniform int chapter;
uniform float clock;
uniform vec2 lens_shift;
uniform float lens_mix;
float halo(vec2 p,vec2 center,vec2 radii) {
	vec2 d=(p-center)/radii;
	return exp(-dot(d,d)*2.);
}
void fragment() {
	float row=(chapter==2 || chapter>=4) ? .5 : 0.;
	vec2 p=vec2(UV.x,(UV.y-row)*2.);
	p=(p-.5)*(1.-.12*lens_mix)+.5+lens_shift;
	// Bring the bridge deck, table and skiff into the sight line above the playable trail.
	p.y=clamp(p.y+.21*(1.-smoothstep(.45,1.,p.y)),.002,.997);
	float river=smoothstep(.62,.81,p.y);
	vec2 uv=p;
	if (chapter==1 || chapter>=4) {
		uv.x+=.0012*river*sin(94.*p.y-clock*1.65+sin(p.x*19.));
	}
	vec3 c=texture(TEXTURE,vec2(uv.x,row+uv.y*.5)).rgb;
	if (chapter==3) {
		float lamps=halo(p,vec2(.728,.396),vec2(.060,.12))+halo(p,vec2(.901,.335),vec2(.072,.14));
		c+=vec3(.085,.042,.011)*lamps*(.76+.20*sin(clock*2.7)+.04*sin(clock*7.));
	}
	if (chapter==5) {
		float l=dot(c,vec3(.27,.60,.13));
		c=mix(vec3(.094,.115,.151),vec3(.625,.651,.685),smoothstep(.13,.93,l));
		float fire=0.;
		float glint=0.;
		for (int i=0;i<3;i++){
			float k=float(i);
			float x=.383+.094*k+.014*sin(k*4.3);
			float y=.493-.037*k;
			float pulse=.78+.16*sin(clock*3.2+k*4.)+.06*sin(clock*8.8-k);
			fire+=pulse*(.42*halo(p,vec2(x,y-.014),vec2(.062,.072))+
				halo(p,vec2(x,y),vec2(.010+.0015*sin(clock*5.+k),.022*pulse)));
			glint+=halo(p,vec2(x,.70),vec2(.023,.069))*(.5+.5*sin(p.y*411.+clock*2.9+k))*pulse;
		}
		c+=vec3(.47,.17,.035)*fire+vec3(.19,.087,.024)*glint;
	}
	COLOR=vec4(c,1.);
}
