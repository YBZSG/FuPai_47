shader_type canvas_item;
render_mode unshaded;

varying vec4 stroke_color;
void vertex(){stroke_color=COLOR;}
void fragment(){
	// The generated black brush supplies coverage; gameplay supplies the pigment.
	COLOR=vec4(stroke_color.rgb,stroke_color.a*texture(TEXTURE,UV).a);
}
