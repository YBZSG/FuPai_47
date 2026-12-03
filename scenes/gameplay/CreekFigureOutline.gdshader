shader_type spatial;
render_mode cull_front, unshaded, depth_draw_never, shadows_disabled;
#include "InkFields.gdshaderinc"
#define FIGURE_OUTLINE
#include "FigureOutlineStroke.gdshaderinc"
#include "CreekTravelerGeometry.gdshaderinc"

void fragment() {
	creek_figure_fade(FRAGCOORD.xy,SCREEN_UV);
	float skin = float(traveler_silhouette);
	if (scholar_collar_piece || scholar_headwear)
		skin = texture(scholar_neck_mask,UV-vec2(4.,0.)).r;
	ALBEDO = outline_ink.rgb*(1.-skin);
	ALPHA = outline_ink.a * (folding_fan ? .51 : (traveler_hat ? .76 : 1.));
}
