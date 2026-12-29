// La couronne qu'un coup arrache au sol : des filets lancés tout autour, chacun à sa hauteur,
// qui s'ouvrent, se déchirent par le haut et retombent. Le maillage est une grille : VERTEX.x
// fait le tour, VERTEX.y monte, tous deux de 0 à 1.
shader_type spatial;
render_mode cull_disabled, shadows_disabled, diffuse_lambert;
#include "coup_matieres.gdshaderinc"

uniform float rayon = 4.5;  // jusqu'où elle s'ouvre
uniform float haut_m = 5.0;
uniform float chute_s = 1.6;
uniform float graine = 0.0;
uniform float age = 0.0;

varying vec2 lu;

void vertex() {
	lu = VERTEX.xy;
	float k = age / chute_s;
	float gros = textureLod(bruit, vec2(lu.x * 4.0, 0.37 + graine), 0.0).r;
	float fin = textureLod(bruit, vec2(lu.x * 13.0, 0.71 + graine), 0.0).r;
	float elan = mix(0.3, 1.2, 0.7 * smoothstep(0.25, 0.75, gros) + 0.3 * fin);
	float monte = haut_m * elan * max(1.0 - pow(1.0 - 2.0 * k, 2.0), 0.0);
	float ouvre = 1.0 - exp(-4.5 * age);
	float r = rayon * mix(0.28, mix(0.5, 0.95, pow(lu.y, 1.4)) * mix(0.85, 1.05, gros), ouvre);
	float a = lu.x * TAU;
	vec3 dehors = vec3(cos(a), 0.0, sin(a));
	VERTEX = dehors * r + vec3(0.0, lu.y * monte, 0.0);
	NORMAL = normalize(dehors + vec3(0.0, 0.5, 0.0) + (fin - 0.5) * vec3(-dehors.z, 0.0, dehors.x) * 2.5);
}

void fragment() {
	float k = age / chute_s;
	float filets = texture(bruit, vec2(lu.x * 11.0, lu.y * 0.35 - age * 0.35 + graine)).r;
	float fins = texture(bruit, vec2(lu.x * 37.0, lu.y * 1.3 - age * 0.9)).b;
	float plein = filets * 0.65 + fins * 0.4;
	float seuil = mix(0.22, 0.72, lu.y) + 0.6 * smoothstep(0.25, 1.0, k);
	if (plein < seuil || trop_pres(FRAGCOORD.xy, length(VERTEX))) {
		discard;
	}
	float mince = 1.0 - smoothstep(0.0, 0.16, plein - seuil);
	if (sorte == 0) {
		ALBEDO = teinte * (0.55 + 0.75 * filets) * (0.8 + 0.35 * mince);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
		float ecume = clamp(smoothstep(0.5, 0.8, fins) * 0.6 + smoothstep(0.55, 1.0, lu.y) * 0.5, 0.0, 1.0);
		ALBEDO = acide_mat(ecume);
		EMISSION = acide_luit(ecume, mince);
		ROUGHNESS = mix(0.12, 0.7, ecume);
		SPECULAR = 0.6;
	}
}
