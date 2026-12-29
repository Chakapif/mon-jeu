// Le torrent d'acide : une masse qui roule, épaisse au milieu, crêtée d'écume, plus haute à
// son front. Le maillage est une grille : VERTEX.x en travers (de -1 à 1), VERTEX.y le long
// (de 0 à 1).
shader_type spatial;
render_mode cull_disabled, shadows_disabled, diffuse_lambert;
#include "coup_matieres.gdshaderinc"

uniform float demi = 4.5;
uniform float front = 19.0;   // jusqu'où il est arrivé
uniform float haut_m = 3.0;
uniform float reste = 1.0;    // de 1 à 0 : il se vide

varying vec2 ici_m;
varying float cote;

float houle(vec2 p) {
	return 0.6 * textureLod(bruit, vec2(p.x * 0.055, p.y * 0.026 - TIME * 0.75), 0.0).r
			+ 0.4 * textureLod(bruit, vec2(p.x * 0.17 + 0.3, p.y * 0.075 - TIME * 1.7), 0.0).r;
}

float dos(vec2 p) {
	float u = clamp(p.x / demi, -1.0, 1.0);
	float arche = sqrt(max(1.0 - u * u, 0.0));
	float crete = 1.0 + 0.55 * exp(-pow((front - 1.6 - p.y) / 1.5, 2.0));
	float nez = smoothstep(front, front - 1.6, p.y);
	return haut_m * arche * mix(0.35, 1.15, houle(p)) * crete * sqrt(nez) * reste * reste;
}

void vertex() {
	vec2 p = vec2(VERTEX.x * demi, VERTEX.y * front);
	ici_m = p;
	cote = VERTEX.x;
	float h = dos(p);
	float dx = dos(p + vec2(0.3, 0.0)) - h;
	float dz = dos(p + vec2(0.0, 0.3)) - h;
	NORMAL = normalize(vec3(-dx, 0.3, -dz));
	VERTEX = vec3(p.x, h + 0.03, p.y);
}

void fragment() {
	float filets = texture(bruit, vec2(ici_m.x * 0.16, ici_m.y * 0.03 - TIME * 1.1)).r;
	float fins = texture(bruit, vec2(ici_m.x * 0.6, ici_m.y * 0.11 - TIME * 2.6)).b;
	float bord = abs(cote) + (filets - 0.5) * 0.3;
	float vide = 0.65 * (1.0 - reste);
	if (bord > 0.97 || filets * 0.6 + fins * 0.4 < vide || trop_pres(FRAGCOORD.xy, length(VERTEX))) {
		discard;
	}
	float ecume = clamp(smoothstep(0.52, 0.72, filets) * 0.7 + smoothstep(0.55, 0.8, fins) * 0.5
			+ smoothstep(0.75, 0.97, bord) * 0.8 + smoothstep(3.0, 0.3, front - ici_m.y) * 0.7, 0.0, 1.0);
	ecume *= 0.55 + 0.75 * fins;
	float mince = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = acide_mat(ecume);
	EMISSION = acide_luit(ecume, clamp(mince + 0.35 * filets, 0.0, 1.0));
	ROUGHNESS = mix(0.1, 0.7, ecume);
	SPECULAR = 0.6;
}
