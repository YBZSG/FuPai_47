shader_type spatial;
render_mode cull_front, unshaded, depth_draw_never, shadows_disabled;
#define FIGURE_OUTLINE
#include "FigureOutlineStroke.gdshaderinc"
#include "CampaignFigure.gdshaderinc"
