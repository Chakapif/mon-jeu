// Les flammes debout sur l'herbe, larges et couchées par le vent. Une par instance ; le
// départ est leur pied, la taille leur hauteur. Trois tirages donnent des formes différentes.
// Elles naissent du sol sans ligne droite, et chacune a sa force : on voit des langues, pas un voile.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "flammes.gdshaderinc"
