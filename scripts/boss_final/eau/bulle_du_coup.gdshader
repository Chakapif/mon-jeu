shader_type spatial;
// Les bulles d'un coup porté : sans brouillard, pour qu'on les voie aussi dans l'encre.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "bulle.gdshaderinc"
