// Le ciel au-dessus du désert : une coupole autour de la caméra. La poussière monte de
// l'horizon, un soleil pâle (ou la lune) la traverse, et un mur de sable barre un côté.
// Une coupole, pas un vrai ciel de Godot : celui-là recalcule ses reflets dès qu'il bouge.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "ciel.gdshaderinc"

varying vec3 sens;

void vertex() {
	VERTEX += (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	sens = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
}

void fragment() {
	vec3 ciel = ciel_vers(normalize(sens), TIME);
	ALBEDO = ciel * (0.985 + 0.03 * fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453));
}
