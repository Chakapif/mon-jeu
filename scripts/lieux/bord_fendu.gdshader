// La pierre cassée au bord d'une zone : une fente en ligne brisée, tantôt large, tantôt fine,
// avec des éclats qui partent au-dehors. La lumière du geste brûle au fond et lèche les bords.
// Le ruban vient de annonce_fendue.gd. UV.x : mètres au-dehors (négatif dedans) ; UV2.x : place
// le long du contour. Rien de cassé en dedans : seulement de la lumière.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://scripts/effets_zone/annonces/annonce.gdshaderinc"

uniform vec3 lisere : source_color = vec3(0.45, 0.06, 0.01);
uniform vec3 lisere_vif : source_color = vec3(0.75, 0.22, 0.07);
uniform float dehors_m = 0.3;

const float VERS_L_OEIL_M = 0.12;  // les dalles de la cour ne sont pas toutes au même niveau
const float ECLAT_M = 0.6;         // un éclat au plus tous les

varying vec3 monde;

float hasard(float n) {
	return fract(sin(n * 127.1 + 11.7) * 43758.5453);
}

// Une ligne brisée entre des hauteurs au hasard : de la pierre, pas une vague.
float brisee(float x) {
	float i = floor(x);
	return mix(hasard(i), hasard(i + 1.0), x - i);
}

void vertex() {
	VERTEX.y += sol_a(VERTEX.xz);
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Avancé sur la ligne du regard : même place à l'écran, mais plus sous une dalle qui dépasse.
	vec3 oeil = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	VERTEX += normalize(oeil - VERTEX) * VERS_L_OEIL_M;
}

void fragment() {
	if (avant_la_limite(monde) < 0.0) {
		discard;
	}
	float x = UV.x;
	float l = UV2.x;
	float pixel = max(fwidth(x), fwidth(l) * 0.5);
	float ouvre = 0.5 + 0.5 * smoothstep(0.0, 0.9, part);

	// La fente principale.
	float milieu = dehors_m * (0.16 + 0.6 * (0.65 * brisee(l * 1.7) + 0.35 * brisee(l * 5.1 + 40.0)));
	float gros = brisee(l * 0.8 + 90.0);
	float large = min((0.006 + 0.075 * gros * gros) * (0.6 + 0.8 * brisee(l * 7.3 + 7.0)) * ouvre, milieu);
	float ecart = abs(x - milieu) - large;

	// Ses éclats : une pointe qui part au-dehors, de travers.
	float case_ = floor(l / ECLAT_M);
	float tirage = hasard(case_ + 300.0);
	float loin = clamp((x - milieu) / max(dehors_m - milieu, 0.01), 0.0, 1.0);
	float pied = (case_ + 0.3 + 0.4 * hasard(case_ + 500.0)) * ECLAT_M + (x - milieu) * (hasard(case_ + 700.0) - 0.5) * 1.6;
	float pointe = abs(l - pied) - 0.032 * tirage * ouvre * (1.0 - loin);
	if (tirage > 0.4 && x > milieu) {
		ecart = min(ecart, pointe + 0.05 * step(0.98, loin));
	}
	float fente = 1.0 - smoothstep(-pixel * 0.5, pixel, ecart);

	// La braise n'est pas égale : elle couve ici, elle brûle là.
	float feu = textureLod(bruit, vec2(l * 0.13, TIME * 0.05), 0.5).r;
	float vif = smoothstep(0.34, 0.62, feu) * (0.7 + 0.3 * smoothstep(0.7, 1.0, part));
	float la = smoothstep(0.0, 0.035, part) * tient();
	float bout = 1.0 - smoothstep(0.55, 1.0, abs(x) / dehors_m);  // le ruban ne se voit pas finir

	// L'ombre de la cassure, puis la lumière sur la pierre, puis le fond de la fente.
	float ombre = 0.7 * exp(-max(ecart, 0.0) * 16.0) * bout;
	float grain = textureLod(bruit, vec2(l * 0.8, x * 0.9), 0.0).b;
	vec3 lumiere = lisere * exp(-max(ecart, 0.0) * 13.0) * (0.06 + 0.8 * vif) * (0.35 + 0.9 * grain) * bout;
	vec3 fond = mix(lisere * (0.12 + 0.88 * vif), lisere_vif, smoothstep(0.15, 1.0, vif * clamp(-ecart / 0.02 + 0.35, 0.0, 1.0)));
	ALBEDO = mix(lumiere, fond, fente) * la;
	ALPHA = clamp(mix(ombre, 0.97, fente), 0.0, 1.0) * la;
}
