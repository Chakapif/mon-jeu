// Ce qui vole au-dessus de la couronne : braises, poussière, éclats d'os, étincelles du vide.
// INSTANCE_CUSTOM : place sur le tour, trois tirages.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_disabled, shadows_disabled;
#include "marqueur.gdshaderinc"

uniform vec3 teinte : source_color = vec3(0.7);
uniform float brille = 0.0;
uniform float monte_m = 1.0;     // négatif : il tombe
uniform float file_m = 0.2;
uniform float taille_m = 0.04;
uniform float etire = 1.0;

varying float vie;

void vertex() {
	vec4 t = INSTANCE_CUSTOM;
	float u = fract(t.y * 7.3 + TIME * mix(0.35, 0.75, t.w));
	vie = smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.55, 1.0, u)) * ne;
	float place = t.x + tourne * 1.6 * TIME + 0.03 * sin(u * 6.0 + t.z * 30.0);
	float angle = place * TAU;
	float loin = rayon + ((t.z - 0.5) * 0.35 + file_m * u * 0.6) * taille;
	float sol = sol_a(place);
	vie *= step(VIDE, sol);
	float haut = abs(monte_m) * taille * mix(0.4, 1.0, t.z) * (monte_m < 0.0 ? 1.0 - u : u);
	vec3 centre = vec3(cos(angle) * loin, max(sol, VIDE) * step(VIDE, sol) + 0.05 + haut, sin(angle) * loin);
	vec3 droite = INV_VIEW_MATRIX[0].xyz;
	vec3 dessus = INV_VIEW_MATRIX[1].xyz;
	float tour = t.w * TAU + (brille > 0.5 ? 0.0 : TIME * 3.0 * (t.z - 0.5));
	vec2 coin = VERTEX.xy * vec2(1.0, etire) * taille_m * sqrt(taille) * mix(0.6, 1.3, t.w);
	coin = brille > 0.5 ? coin : vec2(coin.x * cos(tour) - coin.y * sin(tour), coin.x * sin(tour) + coin.y * cos(tour));
	VERTEX = centre + droite * coin.x + dessus * coin.y;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float rond = 1.0 - smoothstep(mix(0.3, 0.05, brille), 0.5, length(UV - 0.5));
	ALBEDO = teinte;
	EMISSION = teinte * brille * 1.4;
	ALPHA = rond * vie * mix(0.8, 1.0, brille);
}
