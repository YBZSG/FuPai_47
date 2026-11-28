shader_type canvas_item;
render_mode unshaded;
uniform int chapter;
uniform float clock;

void fragment() {
	vec2 p=UV;
	if(chapter==1 || chapter>=4){
		float water=smoothstep(.63,.86,p.y);
		p.x+=.0008*water*sin(110.*p.y-clock*1.4+3.*sin(p.x*8.));
	}
	vec3 ink=texture(TEXTURE,p).rgb;
	if(chapter==3 || chapter==5){
		float warm=smoothstep(.08,.28,ink.r-ink.b);
		ink+=vec3(.055,.027,.004)*warm*(.55+.45*sin(clock*2.7+p.x*26.));
	}
	COLOR=vec4(ink,1.);
}
