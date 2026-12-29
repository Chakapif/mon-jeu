// Les blocs de la couronne : roche brisée, éclats d'os ou plumes. Quand l'ennemi marche, ils
// replongent et ressortent l'un après l'autre, comme une terre qu'on laboure.
// INSTANCE_CUSTOM : place sur le tour, trois tirages. CUSTOM0 : milieu et tirage de la face.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
#include "marqueur.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform bool plume = false;
uniform float haut_m = 0.25;
uniform float large = 2.0;
uniform float penche = 0.4;
uniform float leve_m = 0.0;
uniform float part_autre = 0.0;
uniform float fentes = 0.0;
uniform float pied = 0.0;
uniform float clarte = 0.0;     // ce qu'il garde de sa couleur dans le noir
uniform vec3 couleur : source_color = vec3(0.4);
uniform vec3 autre : source_color = vec3(0.8);
uniform vec3 lueur : source_color = vec3(0.0);
const float PAS_M = 0.8;     // entre deux plongées

varying flat float mince;    // 1 : un bloc de l'autre couleur
varying flat float tirage;
varying vec3 repos;

vec3 tourner(vec3 v, vec3 axe, float angle) {
	return v * cos(angle) + cross(axe, v) * sin(angle) + axe * dot(axe, v) * (1.0 - cos(angle));
}

void vertex() {
	vec4 t = INSTANCE_CUSTOM;
	mince = step(t.w, part_autre);
	tirage = CUSTOM0.w;
	float place = fract(t.x + max(tourne, en_l_air * 0.05) * TIME);
	float angle = place * TAU;
	vec3 dehors = vec3(cos(angle), 0.0, sin(angle));

	float sorti = smoothstep(t.y * 0.5, t.y * 0.5 + 0.5, ne);
	float sol = sol_a(place);
	bool absent = sol < VIDE;  // au-dessus du vide, pas de bloc
	if (!plume && en_l_air < 0.5) {
		sorti *= mix(1.0, 0.5 + 0.5 * cos((parcouru / PAS_M + t.z) * TAU), bouge * 0.9);
	}
	float haut = haut_m * taille * mix(0.5, 1.0, t.y);
	float trapu = plume ? large : large * mix(1.0, 0.42, mince);
	vec3 v = VERTEX * vec3(trapu, 1.0, trapu);
	repos = v + t.yzw * 3.0;
	v *= haut;
	vec3 n = NORMAL / vec3(trapu, 1.0, trapu);
	float bat = sin(TIME * mix(1.2, 2.4, t.z) + t.w * 40.0);
	float tour = plume ? 0.5 * bat : t.z * TAU;
	v = tourner(v, vec3(0.0, 1.0, 0.0), tour - (plume ? angle : 0.0));
	n = tourner(n, vec3(0.0, 1.0, 0.0), tour - (plume ? angle : 0.0));
	// Un bloc bascule vers l'extérieur ; une plume se couche dans le vent.
	vec3 axe = plume ? -dehors : normalize(cross(vec3(0.0, 1.0, 0.0), dehors));
	float angle_penche = penche * mix(0.5, 1.4, t.w) + (plume ? 0.25 * bat : 0.0);
	v = tourner(v, axe, angle_penche);
	n = tourner(n, axe, angle_penche);

	float flotte = max(leve_m, en_l_air * 0.06) * taille * mix(0.4, 1.4, t.w) * (1.0 + 0.35 * bat) * sorti;
	float loin = rayon + (t.z - 0.5) * 0.24 * taille;
	bool grandit = plume || en_l_air > 0.5;  // rien d'où sortir : il grandit sur place
	VERTEX = dehors * loin + v * (grandit ? sorti : 1.0);
	VERTEX.y += sol + flotte - (grandit ? 0.0 : (1.0 - sorti) * haut * 1.2);
	if (absent) {
		VERTEX = vec3(0.0);
	}
	NORMAL = normalize(n);
}

void fragment() {
	vec2 peau = repos.xz * 0.9 + repos.y * vec2(0.7, 0.5);
	float grain = texture(bruit, peau).r;
	vec3 teinte = mix(couleur, autre, mince) * (0.78 + 0.35 * tirage) * (0.6 + 0.8 * grain);
	if (plume) {
		// Les barbes, et la tige plus claire.
		float barbes = 0.85 + 0.15 * sin((UV.y - abs(UV.x) * 0.12) * 150.0);
		teinte = mix(couleur, autre, mince) * barbes * (1.0 - 0.45 * smoothstep(0.6, 1.0, UV.y));
		teinte = mix(teinte, couleur, 1.0 - smoothstep(0.03, 0.1, abs(UV.x)));
	}
	ALBEDO = teinte;
	float veine = exp(-max(texture(bruit, peau * 0.55).g + (grain - 0.5) * 0.15, 0.0) * 13.0);
	float souffle = 0.85 + 0.15 * sin(TIME * 2.2 + repos.x * 9.0);
	EMISSION = lueur * fentes * veine * souffle * 1.3;
	EMISSION += teinte * max(clarte, en_l_air * 0.22);  // la nuit, on la lit encore
	EMISSION += lueur * pied * pow(clamp(1.0 - UV.y * 2.2, 0.0, 1.0), 2.0) * 0.8 * souffle;
}
