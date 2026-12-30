// Le sol se tord en spirale et glisse vers le milieu, comme de l'eau dans un évier : c'est la
// vraie dalle, relue à l'écran. Au bord exact de la zone elle ne bouge pas : aucun raccord.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#define RELIT_ECRAN
#include "tord.gdshaderinc"
