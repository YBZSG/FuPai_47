shader_type spatial;
render_mode cull_front, unshaded, depth_draw_never, shadows_disabled;
#define FIGURE_OUTLINE
#define TAILORED_FIGURE
#define MOUNTED_FIGURE
#include "FigureOutlineStroke.gdshaderinc"
#include "CampaignFigure.gdshaderinc"
