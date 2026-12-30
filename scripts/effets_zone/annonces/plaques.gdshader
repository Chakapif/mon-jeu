// Les morceaux de la dalle qui se soulèvent avant le coup. C'est la vraie dalle, relue à
// l'écran à la place où chaque morceau se trouvait.
shader_type spatial;
render_mode unshaded, depth_draw_always, cull_back, shadows_disabled, fog_disabled;
#define RELIT_ECRAN
#include "plaques.gdshaderinc"
