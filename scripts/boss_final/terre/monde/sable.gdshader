// Le sable : grain, rides du vent, plaques de sable mou, dunes au loin, et le vent qui file
// au ras du sol. Opaque : les annonces relisent ce sol à l'écran (effets_zone/annonces).
// Tout le petit relief est dans la lumière, jamais dans la forme : l'arène reste plate.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

const int TROUS = 8;

uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rides : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D meuble : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dunes : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;

uniform vec3 clair : source_color = vec3(0.6, 0.53, 0.43);
uniform vec3 sombre : source_color = vec3(0.36, 0.31, 0.25);
uniform vec3 poussiere : source_color = vec3(0.66, 0.6, 0.5);
uniform float vent_rad = 0.42;       // d'où il souffle, dans le repère du terrain
uniform float vent_force = 1.0;
uniform float vent_allure = 9.0;     // mètres par seconde, au ras du sol
uniform float relief = 1.0;
uniform float dunes_m = 600.0;       // ce que couvre l'image des dunes ; 0 : aucune
uniform vec4 trous[TROUS];           // place (x, z), rayon, ce qui en est ouvert (0 à 1)
uniform int nombre_trous = 0;

varying vec3 la;
varying vec3 pente;

void vertex() {
	la = VERTEX;
	pente = NORMAL;
}

vec2 tourner(vec2 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * p.x + s * p.y, c * p.y - s * p.x);
}

// Une image de relief, posée à plat et tournée : sa pente, dans le repère du terrain.
vec3 relief_de(sampler2D image, vec2 p, float angle, float metres) {
	vec3 t = texture(image, tourner(p, angle) / metres).xyz;
	vec2 bosse = vec2(t.x * 2.0 - 1.0, 1.0 - t.y * 2.0);
	return vec3(tourner(bosse, -angle), t.z);
}

void fragment() {
	vec2 p = la.xz;
	float loin = length(VERTEX);
	vec3 large = texture(bruit, p * 0.0113).rgb;
	vec3 moyen = texture(bruit, tourner(p, 1.1) * 0.047).rgb;

	// Un trou s'ouvre : son bord est rongé, et le sable y penche avant de tomber.
	float bord = 10.0;
	vec2 vers_trou = vec2(0.0);
	for (int i = 0; i < nombre_trous; i++) {
		vec2 ecart = trous[i].xy - p;
		float d = length(ecart);
		float ronge = (texture(bruit, p * 0.21).b - 0.5) * 0.34;
		float reste = d - trous[i].z * trous[i].w + ronge;
		if (reste < bord) {
			bord = reste;
			vers_trou = ecart / max(d, 0.01);
		}
	}
	if (bord < 0.0) {
		discard;
	}

	vec3 n = normalize(pente);
	float creux = 0.5;
	vec2 vu = p / dunes_m + 0.5;
	float dans = dunes_m > 0.0 ? smoothstep(0.0, 0.06, min(min(vu.x, vu.y), min(1.0 - vu.x, 1.0 - vu.y))) : 0.0;
	if (dans > 0.0) {
		vec3 d = texture(dunes, vu).xyz;
		vec2 g = d.xy * 2.0 - 1.0;
		n = normalize(mix(n, vec3(g.x, sqrt(max(1.0 - dot(g, g), 0.02)), g.y), dans));
		creux = mix(creux, d.z, dans);
	}
	float raide = smoothstep(0.06, 0.13, 1.0 - n.y);  // le talus d'une dune : lisse, sans rides

	// Les rides suivent le vent, mais jamais au cordeau ; par plaques, du sable mou. Ce qui
	// les courbe est très flou (le bruit, réduit) : plus fin, elles se referment en boucles,
	// comme les veines d'une planche.
	vec2 tordu = p + (textureLod(bruit, p * 0.0113, 5.0).xy - 0.5) * 7.0;
	vec3 r1 = relief_de(rides, tordu, vent_rad + 1.5708, 4.3);
	vec3 r2 = relief_de(rides, tordu, vent_rad + 1.5708 + 0.14, 6.1);
	vec3 m1 = relief_de(meuble, p, 0.6, 4.7);
	float autre = smoothstep(0.44, 0.56, moyen.r);
	vec3 ride = mix(r1, r2, autre);
	float mou = clamp(smoothstep(0.44, 0.60, large.g * 0.6 + moyen.g * 0.4) + raide, 0.0, 1.0);
	vec3 petit = mix(ride, m1, mou);
	float pres = 1.0 - smoothstep(18.0, 75.0, loin);
	n.xz += petit.xy * relief * 0.75 * mix(0.25, 1.0, pres);

	// Des nappes de sable filent au ras du sol et comblent les rides un instant.
	vec2 v = tourner(p, vent_rad);
	float long_ = texture(bruit, vec2(v.x * 0.021 - TIME * vent_allure * 0.021, v.y * 0.17)).r;
	float rafale = texture(bruit, vec2(v.x * 0.006 - TIME * vent_allure * 0.0052, v.y * 0.019 + 0.3)).g;
	float file = smoothstep(0.34, 0.74, long_ * rafale * 2.0) * vent_force;
	// Dedans, des filets minces, plus rapides que la nappe. Ce qui les courbe est très flou,
	// comme pour les rides : un bruit fin les enroulait en veines de marbre.
	float onde = textureLod(bruit, vec2(v.x * 0.012 - TIME * vent_allure * 0.012, v.y * 0.02), 5.0).r - 0.5;
	float fil = texture(bruit, vec2(v.x * 0.016 - TIME * vent_allure * 0.0192, v.y * 0.35 + onde * 0.35)).b * 0.6
			+ texture(bruit, vec2(v.x * 0.027 - TIME * vent_allure * 0.035 + 0.37, v.y * 0.8 + onde * 0.8)).r * 0.4;
	float filets = file * smoothstep(0.40, 0.74, fil);
	n.xz *= 1.0 - 0.45 * file;

	// Près d'un trou, tout glisse vers lui.
	float glisse = 1.0 - smoothstep(0.0, 0.85, bord);
	n.xz += vers_trou * glisse * 0.75;

	n = normalize(n);
	vec3 g1 = texture(grain, p / 1.55).rgb;
	vec3 g2 = texture(grain, tourner(p, 0.8) / 6.3).rgb;
	vec3 grains = mix(vec3(0.5), g1 * 0.6 + g2 * 0.4, 0.9);
	float ton = clamp(0.5 + (large.r - 0.5) * 1.2 + (moyen.b - 0.5) * 0.5 + (petit.z - 0.5) * 0.28 * pres, 0.0, 1.0);
	vec3 teinte = mix(sombre, clair, ton) * (0.45 + 1.1 * grains);
	filets *= smoothstep(0.08, 0.34, g1.g);  // du sable qui vole, pas un voile lisse
	teinte = mix(teinte, poussiere * 1.1, clamp(file * 0.22 + filets * 0.42, 0.0, 0.65));
	teinte *= mix(0.62, 1.0, clamp(creux * 2.0, 0.0, 1.0)) * (1.0 - 0.55 * glisse * glisse);
	ALBEDO = teinte;
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
}
