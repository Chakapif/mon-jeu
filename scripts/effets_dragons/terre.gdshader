// Le sol frappé, de l'annonce à la trace : l'herbe jaunit, roussit, se fend et couve ; le
// coup y passe ; puis il refroidit et s'efface. UV.y : tirage du morceau. Le maillage suit le
// relief et dépasse la zone d'un mètre (zone_dragon.gd) : le sol abîmé se perd dans l'herbe.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, diffuse_lambert, specular_disabled, shadows_disabled;
#include "terre.gdshaderinc"
#include "res://scripts/effets_zone/annonces/lisere.gdshaderinc"
#include "bord.gdshaderinc"

uniform sampler2D terre : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte_terre : source_color = vec3(1.0);
uniform vec3 seche : source_color = vec3(0.42, 0.31, 0.13);   // l'herbe qui jaunit
uniform vec3 suie : source_color = vec3(0.02, 0.017, 0.015);
uniform vec3 braise : source_color = vec3(0.82, 0.34, 0.11);
uniform vec3 vive : source_color = vec3(1.0, 0.7, 0.28);
uniform float roussit = 1.0;    // l'annonce brûle l'herbe
uniform float met_a_nu = 0.0;   // ou elle la retourne : la terre se voit
uniform float fend_m = 0.12;
uniform float couve = 1.0;      // la braise dans les fentes
uniform float levees = 0.4;     // part des morceaux qui se lèvent (mottes.gdshader)
uniform float brule_apres = 1.0;  // le coup noircit tout

varying vec2 place;
varying vec3 haut;

void vertex() {
	place = VERTEX.xz;
	// Rapproché de la caméra le long du regard : l'image ne bouge pas, et les bosses du
	// terrain ne passent plus au travers.
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.988;
	haut = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	float pixel = max(length(dFdx(place)), length(dFdy(place)));
	vec2 ici_bas = relever(place);
	float dedans = ici_bas.g;
	float sec = au_sec(ici_bas.r);
	float loin = loin_de_lui(place);
	float w = travail_a(loin);
	float t = passe_a(loin);
	float frappe = smoothstep(0.0, 0.05, t);
	vec4 gros = texture(bruit, place * 0.11);
	vec4 moyen = texture(bruit, place * 0.37 + 0.3);
	vec4 fin = texture(bruit, place * 1.1);
	float levee = step(fract(UV.y * 3.77), levees) * lache(loin, UV.y);

	// Les fentes : brisées, plus ou moins ouvertes, jamais un carrelage. Fines au début, et
	// beaucoup ne s'ouvrent qu'à la fin ou restent closes.
	// Elles ne suivent pas les morceaux découpés, trop droits : un réseau tordu par le bruit.
	vec4 maille = texture(bruit, place * 0.052 + 0.045 * vec2(gros.r, moyen.r) + 0.012 * fin.rb);
	float cote = maille.g * 0.85 + (moyen.b - 0.45) * 0.22;
	float bord = bord_brise(dedans, maille, moyen.b);
	float prise = gagne_l_herbe(bord, moyen.r + gros.r - 0.95);
	float court_dehors = smoothstep(-0.7, 0.25, bord + (gros.r - 0.5) * 1.2);  // les fentes, jusqu'où
	float bee = max(w * w, 0.8 * frappe);
	float choisie = smoothstep(0.62 - 0.4 * bee, 0.95 - 0.35 * bee, gros.r + 0.25 * gros.b);
	float ouverte = fend_m * 0.5 * (0.15 + 1.9 * bee) * choisie;
	float fente = (1.0 - smoothstep(ouverte * 0.4, ouverte + pixel * 1.5, cote)) * smoothstep(0.0, 1.0, ouverte / (pixel + 0.004)) * step(0.001, fend_m) * step(0.01, bee) * court_dehors;
	float trou = max(fente, 0.96 * levee);

	// L'herbe jaunit par plaques, puis la suie gagne depuis les fentes.
	float tache = moyen.r * 0.5 + gros.r * 0.7 + 0.18 * fin.r - 0.25 * exp(-max(cote, 0.0) * 5.0);
	float jaune = prise * roussit * smoothstep(0.95, 0.25, tache - 0.75 * w) * smoothstep(0.0, 0.2, w);
	float noir = prise * roussit * smoothstep(0.9, 0.42, tache + 0.6 - 0.8 * w);
	float nue = prise * met_a_nu * smoothstep(0.85, 0.35, tache - 0.55 * bee) * bee;
	float brulee = brule_apres * frappe * smoothstep(0.0, 1.1, dedans + (moyen.r + gros.r - 0.75) * 1.6) * smoothstep(-1.0, -0.5, bord);
	noir = max(noir, brulee * mix(0.72, 1.0, smoothstep(0.3, 0.6, gros.r + 0.3 * fin.r)));

	vec3 sol = mix(seche * (0.6 + 0.8 * fin.r), texture(terre, place * 0.33).rgb * teinte_terre, nue);
	float a = max(jaune * 0.72, nue * 0.94);
	// Brûlée, la terre se voit encore : cendre grise par plaques, suie dans les creux.
	vec3 cendre = texture(terre, place * 0.33).rgb * teinte_terre * (0.16 + 0.34 * fin.r) + 0.03 * moyen.b;
	sol = mix(sol, mix(suie, cendre, smoothstep(0.25, 0.6, moyen.r + 0.3 * gros.b)), noir);
	a = max(a, noir * 0.93);
	sol = mix(sol, suie * 0.4, trou);
	a = max(a, 0.97 * trou);

	// La braise : au fond des fentes, puis en veines dans la suie.
	float court = 0.5 + 0.9 * textureLod(bruit, place * 0.13 - vec2(TIME * 0.10, TIME * 0.06), 1.0).r;
	float coeur = exp(-max(cote, 0.0) * mix(40.0, 22.0, w)) * mix(0.1, 1.0, choisie) * smoothstep(0.35, 0.75, moyen.r + 0.3 * w);
	float veine = pow(1.0 - abs(moyen.r * 2.0 - 1.0), 14.0) * smoothstep(0.35, 0.8, noir);
	float ici = couve * tient() * w * w * (1.3 * coeur + 0.35 * veine) * (1.0 - 0.6 * levee) * court;
	ici *= court_dehors;
	float chaud = chaud_a(loin) * court_dehors;
	// Après le feu : une croûte noire, rouge au fond des fentes, jamais une nappe de lumière.
	float reste = chaud * (1.1 * exp(-max(cote, 0.0) * 26.0) * smoothstep(0.3, 0.6, gros.r) + 0.55 * veine + 0.3 * smoothstep(0.62, 0.85, fin.b) * chaud);
	// Le front du feu, au moment où il passe.
	float front = t >= 0.0 ? exp(-t * 16.0) * step(0.0, bord) * chauffe_du_coup : 0.0;
	float feu = ici + reste * court + front * 0.8 * (0.3 + fin.b);
	feu *= mix(0.25, 1.0, sec);
	a *= sec;
	vec3 lueur = mix(braise, vive, clamp(feu * 0.75 - 0.45, 0.0, 1.0)) * feu;
	a = max(a, clamp(feu, 0.0, 1.0));

	// Tout s'efface à la fin, par plaques.
	float part_usee = smoothstep(reste_s * 0.55, reste_s, age);
	a *= 1.0 - smoothstep(part_usee * 1.4 - 0.35, part_usee * 1.4, 1.02 - tache * 0.55 - 0.45 * step(part_usee, 0.001)) * step(0.001, part_usee);
	a *= 1.0 - smoothstep(reste_s * 0.9, reste_s, age);

	float le_long = atan(place.y - origine.y, place.x - origine.x) * 7.0 + length(place - origine) * 0.8;
	float avant = a;
	poser_le_bord(bord, le_long, cote, place, pixel, lueur, a);
	sol *= avant / max(a, 0.001);
	NORMAL = haut;
	ALBEDO = sol;
	EMISSION = lueur;
	ALPHA = clamp(a, 0.0, 1.0);
}
