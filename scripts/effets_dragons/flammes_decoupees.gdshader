// Les mêmes flammes que flammes.gdshader, en moins cher (système « flammes_legeres ») : découpées au
// lieu d'être fondues, elles se cachent l'une l'autre, et il y en a moins au loin.
shader_type spatial;
render_mode unshaded, depth_draw_opaque, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
#define DECOUPEES
#include "flammes.gdshaderinc"
