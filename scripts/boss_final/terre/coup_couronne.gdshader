// La couronne qu'un coup arrache au sol : des filets lancés tout autour, chacun à sa hauteur,
// qui s'ouvrent, se déchirent par le haut et retombent. Le sable se défait en grains, l'acide
// en gouttes. Le maillage est une grille : VERTEX.x fait le tour, VERTEX.y monte, tous deux
// de 0 à 1.
shader_type spatial;
render_mode cull_disabled, shadows_disabled, diffuse_lambert;
#include "coup_matieres.gdshaderinc"

uniform float rayon = 4.5;  // jusqu'où elle s'ouvre
uniform float haut_m = 5.0;
uniform float chute_s = 1.6;
uniform float graine = 0.0;
uniform float age = 0.0;

const float GRAIN_M = 0.03;

varying vec2 lu;
varying vec2 metres;  // la même place, en mètres : le grain du sable a partout la même taille

void vertex() {
	lu = VERTEX.xy;
	float k = age / chute_s;
	float gros = textureLod(bruit, vec2(lu.x * 4.0, 0.37 + graine), 0.0).r;
	float fin = textureLod(bruit, vec2(lu.x * 13.0, 0.71 + graine), 0.0).r;
	// De larges gerbes, jamais des pointes.
	float large = textureLod(bruit, vec2(lu.x * 3.0, 0.37 + graine), 0.0).r;
	float elan = mix(0.5, 1.15, 0.75 * smoothstep(0.25, 0.75, large) + 0.25 * gros);
	float monte = haut_m * elan * max(1.0 - pow(1.0 - 2.0 * k, 2.0), 0.0);
	float ouvre = 1.0 - exp(-4.5 * age);
	float r = rayon * mix(0.28, mix(0.5, 0.95, pow(lu.y, 1.4)) * mix(0.85, 1.05, gros), ouvre);
	float a = lu.x * TAU;
	vec3 dehors = vec3(cos(a), 0.0, sin(a));
	VERTEX = dehors * r + vec3(0.0, lu.y * monte, 0.0);
	NORMAL = normalize(dehors + vec3(0.0, 0.5, 0.0) + (fin - 0.5) * vec3(-dehors.z, 0.0, dehors.x) * 2.5);
	if (sorte == 0) {
		NORMAL = normalize(dehors * 0.35 + vec3(0.0, 1.2, 0.0));  // une poudre prend le jour de partout
	}
	metres = vec2(a * rayon * 0.75, lu.y * monte);
}

// Un tirage par grain, de 0 à 1.
float tirer(vec2 grain) {
	return fract(sin(dot(grain, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float k = age / chute_s;
	if (sorte == 0) {
		float filets = texture(bruit, metres * vec2(0.22, 0.06) + vec2(graine, graine - age * 0.20)).r;
		float fins = texture(bruit, metres * vec2(0.60, 0.18) + vec2(0.0, graine - age * 0.50)).r;
		float veines = texture(bruit, metres * vec2(0.33, 0.12) + vec2(graine, -age * 0.40)).b;
		float plein = filets * 0.6 + fins * 0.3 + veines * 0.25;
		float seuil = mix(0.36, 0.56, lu.y) + 0.40 * smoothstep(0.45, 1.0, k);
		float dense = pow(clamp((plein - seuil) / 0.30, 0.0, 1.0), 1.3) * mix(1.15, 0.55, lu.y) + 0.05 * (1.0 - min(k, 1.0)) * step(0.4, plein);
		// De loin, un grain ne descend pas sous la taille d'un pixel.
		float pas = GRAIN_M * exp2(ceil(max(log2(length(fwidth(metres)) / GRAIN_M), 0.0)));
		float grain = tirer(floor(metres / pas));
		if (dense < grain || trop_pres(FRAGCOORD.xy, length(VERTEX))) {
			discard;
		}
		ALBEDO = teinte * (0.62 + 0.65 * filets) * (0.85 + 0.3 * grain);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
		// En mètres, sans l'étirer : des langues et des paquets d'acide, pas des brins.
		float filets = texture(bruit, metres * vec2(0.12, 0.09) + vec2(graine, graine - age * 0.12)).r;
		float fins = texture(bruit, metres * vec2(0.30, 0.24) + vec2(0.0, graine - age * 0.3)).b;
		float plein = filets * 0.8 + fins * 0.25;
		float seuil = mix(0.22, 0.66, lu.y * lu.y) + 0.85 * smoothstep(0.2, 0.85, k);  // elle se troue tôt : il n'en retombe que des gouttes
		if (plein < seuil || trop_pres(FRAGCOORD.xy, length(VERTEX))) {
			discard;
		}
		float mince = 1.0 - smoothstep(0.0, 0.16, plein - seuil);
		// Une nappe liquide ondule : lisse, elle ressemblait à une feuille découpée.
		NORMAL = normalize(NORMAL + (vec3(filets, fins, texture(bruit, metres * 0.21 + graine).r) - 0.45) * 1.6);
		float ecume = clamp(smoothstep(0.5, 0.8, fins) * 0.6 + smoothstep(0.55, 1.0, lu.y) * 0.5, 0.0, 1.0);
		ALBEDO = acide_mat(ecume);
		EMISSION = acide_luit(ecume, mince);
		ROUGHNESS = mix(0.12, 0.7, ecume);
		SPECULAR = 0.6;
	}
}
