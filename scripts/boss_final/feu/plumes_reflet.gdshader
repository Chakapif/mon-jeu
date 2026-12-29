shader_type spatial;
render_mode unshaded, cull_disabled, depth_prepass_alpha, shadows_disabled;
// Le reflet de l'aigle sur la lave : ses braises, et la lueur de son corps qui tremble sur la
// croûte. Seul le vrai Phénix en a un : il doit se voir de loin, sur la croûte noire comme
// sur les fentes.
#define REFLET
#include "res://scripts/boss_final/feu/plumes_brulees.gdshaderinc"
