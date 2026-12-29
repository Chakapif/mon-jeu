shader_type spatial;
// Au-dessus d'un personnage : un mur le cache, comme avant.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://scripts/signes/signe.gdshaderinc"
