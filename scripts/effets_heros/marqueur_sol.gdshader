// Le sol sous l'ennemi choisi : fendu, dans sa matière, sans bord net ni liseré. Le dessin
// tient au sol : quand l'ennemi marche, c'est la terre qui se fend sous lui.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_disabled;
#include "marqueur.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float tour_m = 4.3;
#include "res://scripts/effets_zone/annonces/matiere.gdshaderinc"

uniform float large_m = 0.5;
uniform float ouvre = 0.1;       // largeur des fentes
uniform float rayonne = 0.0;
uniform float clarte = 0.0;      // ce qu'il garde de sa couleur dans le noir
uniform vec3 terre : source_color = vec3(0.1);
uniform vec3 lueur : source_color = vec3(0.0);
const float DESSUS_M = 0.05;

varying vec2 ici;       // sur le terrain
varying float travers;  // de -1, dedans, à 1, dehors
varying float la;       // 0 : au-dessus du vide, ou en l'air

void vertex() {
	travers = UV.y * 2.0 - 1.0;
	float loin = rayon + travers * large_m * 0.5 * taille;
	float angle = UV.x * TAU;
	float sol = sol_a(UV.x);
	la = step(VIDE, sol) * (1.0 - en_l_air);
	VERTEX = vec3(cos(angle) * loin, sol * step(VIDE, sol) + DESSUS_M, sin(angle) * loin) * (1.0 - en_l_air);
	ici = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float pixel = length(fwidth(ici));
	vec2 p = ici / taille;
	float gros = grain(p, 0.45, pixel).r;
	float fin = grain(p, 1.9, pixel).r;
	float pris = smoothstep(0.1, 0.55, 1.0 - abs(travers) + (gros - 0.5) * 1.1 + (fin - 0.5) * 0.5) * ne;
	float cote = grain(p, 0.6, pixel).g + (fin - 0.5) * 0.12;
	float fente = ouvre > 0.0 ? 1.0 - smoothstep(ouvre * 0.5, ouvre, cote) : 0.0;
	float pres = exp(-max(cote, 0.0) * 5.0);
	float pose = motif(depot_motif, p * 2.0, UV.x * tour_m, travers, pres, pixel) * depot_force;
	float luit = motif(fil_motif, p * 2.0, UV.x * tour_m, travers, pres, pixel) * fil_force;
	ALBEDO = mix(mix(terre * (0.7 + 0.6 * fin), depot, pose * 0.7), fond, fente);
	EMISSION = (lueur * rayonne * (fente * 1.1 + 0.25 * pres) + fil * luit) * pris;
	EMISSION += ALBEDO * clarte * 0.6;
	ALPHA = la * clamp(pris * max(0.72 + 0.2 * pose, fente), 0.0, 1.0);
}
