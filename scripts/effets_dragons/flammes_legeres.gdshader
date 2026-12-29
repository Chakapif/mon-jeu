// Les mêmes flammes que flammes.gdshader, en moins cher (système « flammes_legeres ») : on s'arrête
// dès que l'image est vide, et il y en a moins au loin. Toujours fondues : les découper net donnait
// des silhouettes de carton.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
#define LEGERES
#include "flammes.gdshaderinc"
