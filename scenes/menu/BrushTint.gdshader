shader_type canvas_item;
varying vec4 pigment;
void vertex(){pigment=COLOR;}
void fragment(){COLOR=vec4(pigment.rgb,texture(TEXTURE,UV).a*pigment.a);}

