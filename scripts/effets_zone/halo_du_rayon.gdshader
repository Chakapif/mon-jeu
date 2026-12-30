// La lueur violette de l'air tout autour du rayon : un tuyau plus large, vu de l'intérieur,
// le cœur noir passe devant. Il garde partout la même largeur, seule sa lumière change : là
// où il s'évaserait, ses côtés ne s'effaceraient plus et on en verrait la forme.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_front, shadows_disabled, fog_disabled;
#include "rayon.gdshaderinc"

uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);

varying vec3 long_vue;
varying float metres;

void vertex() {
	vec3 dehors;
	vec3 long;
	peau_du_rayon(UV, 0.0, dehors, long);
	VERTEX = axe_du_rayon(UV.y) + dehors * grosseur * 1.75;
	NORMAL = dehors;
	metres = UV.y * distance(foyer, fin);
	long_vue = normalize((MODELVIEW_MATRIX * vec4(long, 0.0)).xyz);
}

void fragment() {
	vec3 regard = normalize(VIEW - long_vue * dot(VIEW, long_vue) + vec3(0.0001));
	float face = clamp(abs(dot(NORMAL, regard)), 0.0, 1.0);
	// Vu dans son axe, comme depuis le héros qu'il vise, le tuyau ferait un anneau : il s'éteint.
	float de_cote = 1.0 - smoothstep(0.55, 0.85, abs(dot(VIEW, long_vue)));
	float n = texture(bruit, vec2(UV.x + TIME * 0.2, metres * 0.04 - TIME * 1.3)).r;
	float bouts = smoothstep(0.08, 0.34, UV.y) * (1.0 - smoothstep(0.85, 1.0, UV.y)) * smoothstep(0.0, 0.25, age / part_s - UV.y);
	ALBEDO = magie * smoothstep(0.1, 1.0, face) * face * (0.3 + 0.6 * n) * ouverture(UV.y) * bouts * de_cote;
}
