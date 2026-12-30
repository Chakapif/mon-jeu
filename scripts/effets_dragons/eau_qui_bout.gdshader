// Le mur de feu posé sur l'eau : elle frémit, puis bout à gros bouillons, puis retombe. Mêmes
// tuiles que sillon.gdshader (mur.gd) et même bord : là où il passe, l'eau brûle.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_lambert, skip_vertex_transform, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float part = 0.0;       // l'annonce, de 0 à 1
uniform float temps = -10.0;    // secondes depuis le premier feu ; négatif : pas encore
uniform float force = 1.0;      // 1 : elle bout ; 0 : elle est retombée
float tient() { return force; }
#include "res://scripts/effets_zone/annonces/lisere.gdshaderinc"
#include "bord.gdshaderinc"

uniform vec3 eau : source_color = vec3(0.12, 0.27, 0.3);
uniform vec3 ecume : source_color = vec3(0.8, 0.88, 0.85);
uniform vec3 ciel : source_color = vec3(0.44, 0.4, 0.5);  // ce que l'eau en reflète, en rasant
uniform float bouillon_m = 0.4;

const float DEHORS = 0.6;

varying vec3 monde;
varying vec3 pente;     // la surface des bouillons, lisse, dans le monde
varying float moitie;   // mètres jusqu'au bord exact ; négatif dehors
varying float bout;     // 0 : elle frémit ; 1 : elle bout
varying float bosse;    // 0 : à plat ; 1 : au sommet d'un bouillon

vec2 hasard(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5);
}

// Des dômes d'eau qui gonflent, s'étalent et retombent, chacun à son heure. Aucune arête.
float domes(vec2 p, float par_m, float graine) {
	vec2 q = p * par_m;
	vec2 g = floor(q);
	float h = 0.0;
	for (int i = -1; i <= 1; i++) {
		for (int j = -1; j <= 1; j++) {
			vec2 c = g + vec2(float(i), float(j));
			vec2 k = hasard(c + graine);
			float t = TIME * (0.55 + 0.5 * k.x) + k.y * 9.0;
			float vie = fract(t);
			vec2 ou = c + 0.5 + 0.3 * (hasard(c + floor(t) * 7.0 + graine) * 2.0 - 1.0);
			vec2 d = (q - ou) / mix(0.3, 0.85, sqrt(vie));
			float m = max(1.0 - dot(d, d), 0.0);
			h += m * m * sin(vie * PI);
		}
	}
	return h;
}

float bouillons(vec2 p) {
	return 0.7 * domes(p, 0.55, 0.0) + 0.3 * domes(p, 1.05, 5.0);
}

// De petites bulles rondes qui montent crever. x : la bulle ; y : son bord clair.
vec2 bulles(vec2 p, float par_m, float combien) {
	vec2 q = p * par_m;
	vec2 g = floor(q);
	vec2 h = hasard(g);
	float t = TIME * (0.8 + 0.9 * h.x) + h.y * 9.0;
	float vie = fract(t);
	vec2 ou = 0.5 + 0.2 * (hasard(g + floor(t) * 7.0) * 2.0 - 1.0);
	float r = 0.08 + 0.18 * vie;
	float d = length(fract(q) - ou);
	float la = step(hasard(g + floor(t) * 3.0).x, combien) * (1.0 - smoothstep(0.8, 1.0, vie));
	return la * vec2(smoothstep(r, r * 0.5, d), smoothstep(0.09, 0.0, abs(d - r)));
}

void vertex() {
	vec3 a = mix(MODEL_MATRIX[0].xyz, MODEL_MATRIX[2].xyz, VERTEX.x);
	vec3 b = mix(MODEL_MATRIX[1].xyz, MODEL_MATRIX[3].xyz, VERTEX.x);
	float large = length(b.xz - a.xz);
	float travers = VERTEX.z + (VERTEX.z * 2.0 - 1.0) * DEHORS / max(large, 0.1);
	vec3 p = mix(a, b, travers);
	moitie = (1.0 - abs(travers * 2.0 - 1.0)) * large * 0.5;
	bout = smoothstep(0.0, 0.8, temps - mix(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, VERTEX.x)) * force;
	// Plats au bord : il reste lisible.
	float haut = bouillon_m * bout * smoothstep(0.0, 0.9, moitie);
	bosse = bouillons(p.xz);
	pente = vec3(bosse - bouillons(p.xz + vec2(0.2, 0.0)), 0.0, bosse - bouillons(p.xz + vec2(0.0, 0.2))) * haut / 0.2;
	p.y += 0.05 + bosse * haut;
	monde = p;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz * 0.995;
}

void fragment() {
	float pixel = max(length(dFdx(monde.xz)), length(dFdy(monde.xz)));
	vec2 ici = monde.xz;
	vec2 derive = TIME * vec2(0.13, -0.1);
	vec4 gros = texture(bruit, ici * 0.12);
	vec4 moyen = texture(bruit, ici * 0.31 + 0.2);
	vec4 maille = texture(bruit, ici * 0.052 + 0.045 * vec2(gros.r, moyen.r));
	// Les rides se croisent par-dessus les bouillons.
	// (Le vert de « bruit » est fait de cailloux : il n'a rien à faire dans l'eau.)
	vec2 rides = vec2(texture(bruit, ici * 0.42 + derive * 1.6).r, texture(bruit, ici.yx * 0.42 - derive * 1.6).r)
			+ vec2(texture(bruit, ici.yx * 0.93 - derive * 2.4).r, texture(bruit, ici * 0.93 + derive * 2.4).r) - 0.96;
	vec3 n = normalize(vec3(pente.x, 1.0, pente.z) + vec3(rides.x, 0.0, rides.y) * (0.12 * part + 0.35 * bout));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);  // vue de dessus, quel que soit le sens de la tuile
	// L'écume : des traînées que le courant étire, chassées des bouillons vers les creux.
	float large = texture(bruit, ici * 0.17 + derive * 0.6 + 0.06 * (moyen.rb - 0.5)).r;
	float fine = texture(bruit, ici * 0.34 - derive * 0.9 + 0.12 * gros.rb).b * 0.6 + texture(bruit, ici * 0.81 + derive * 1.3).b * 0.4;
	float creux = 1.0 - smoothstep(0.15, 0.75, bosse);
	float trainees = smoothstep(0.55, 0.82, fine + 0.35 * (large - 0.48) + 0.1 * creux) * bout;
	// Deux tailles, clairsemées, plus serrées là où l'écume passe : pas de quadrillage.
	float serrees = (0.12 + 0.5 * smoothstep(0.35, 0.6, large)) * max(0.7 * part * force, bout);
	vec2 petites = bulles(ici + 0.35 * rides, 3.1, serrees * 0.7) + bulles(ici.yx * mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) + 0.2 * rides, 6.7, serrees);
	float mousse = clamp(trainees * (0.35 + 0.5 * fine) + petites.y * 0.22 + petites.x * 0.1, 0.0, 0.85);
	// Le ciel dans l'eau, comme au lac : presque rien vu d'en haut, beaucoup en rasant.
	float rase = 1.0 - clamp(dot(n, normalize(CAMERA_POSITION_WORLD - monde)), 0.0, 1.0);
	float dedans = smoothstep(-0.1, 0.35, moitie);
	float a = dedans * max(max(0.3 * part, 0.88 * bout) * force, mousse * max(part * force, bout));
	vec3 couleur = mix(eau * (0.45 + 0.5 * smoothstep(0.2, 0.9, bosse)), ecume, mousse);
	float bord = bord_brise(moitie, maille, moyen.b);
	vec3 lueur = vec3(0.0);
	float avant = a;
	poser_le_bord(bord, (monde.x + monde.z) * 1.3, maille.g * 0.85 + (moyen.b - 0.45) * 0.22, monde.xz, pixel, lueur, a);
	ALBEDO = couleur * avant / max(a, 0.001);
	ROUGHNESS = mix(0.18, 0.7, mousse);
	SPECULAR = 0.4;
	EMISSION = lueur * 1.1 + ciel * rase * rase * rase * 0.6 * (1.0 - mousse) * avant;
	ALPHA = clamp(a, 0.0, 1.0);
}
