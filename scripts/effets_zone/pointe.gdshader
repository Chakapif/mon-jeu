// Des pointes de roche percent le sol dès l'annonce et montent peu à peu. Au coup elles
// jaillissent (les lances d'ombre), tiennent un instant, puis s'effritent face par face. Une par instance ; INSTANCE_CUSTOM : place le long du coup,
// tirage, hauteur en mètres. CUSTOM0 : milieu de la face, tirage de la face (roche.gd).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx, shadows_disabled, fog_disabled;
#include "annonces/limite.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(1.0, 0.16, 0.12);
uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);
uniform vec3 roche : source_color = vec3(0.06, 0.055, 0.075);
uniform float part = 0.0;
uniform float age = -1.0;
uniform float onde_s = 0.12;
uniform float tient_s = 0.3;
uniform float defait_s = 0.45;
uniform float affleure = 0.34;  // la part de chaque pointe déjà sortie juste avant le coup
uniform float jaillit = 1.0;    // et après lui
uniform float veine_force = 1.0;

varying float feu;
varying float monte;   // hauteur au-dessus du sol, en mètres
varying float parti;   // 0 : en place ; 1 : tombée
varying float face;
varying vec2 grain;

void vertex() {
	float h = INSTANCE_CUSTOM.z;
	float t = age - INSTANCE_CUSTOM.x * onde_s - INSTANCE_CUSTOM.y * 0.05;
	// Pendant l'annonce les pointes affleurent l'une après l'autre, et tremblent.
	float gagne = clamp(part * 1.45 - INSTANCE_CUSTOM.x * 0.4, 0.0, 1.0);
	float sorti = smoothstep(0.45 * INSTANCE_CUSTOM.y, 0.55 + 0.45 * INSTANCE_CUSTOM.y, gagne + 0.06 * smoothstep(0.0, 0.1, part));
	// Par à-coups : la roche force, bloque, force encore.
	sorti = mix(sorti, (floor(sorti * 4.0) + smoothstep(0.0, 0.35, fract(sorti * 4.0))) / 4.0, 0.7);
	float sortie = sorti * (affleure + 0.01 * sin(TIME * 45.0 + INSTANCE_CUSTOM.y * 40.0));
	if (age >= 0.0) {
		float k = clamp(t / 0.09, 0.0, 1.0) - 1.0;
		sortie = mix(affleure, jaillit, 1.0 + 1.9 * k * k * k + 0.9 * k * k);  // un peu trop loin, puis en place
	}
	vec3 centre = CUSTOM0.xyz;
	float seule = CUSTOM0.w;
	// Chaque face lâche à son tour : le haut d'abord.
	float depart = tient_s + defait_s * (0.45 * (1.0 - clamp(centre.y, 0.0, 1.0)) + 0.25 * seule);
	float chute = max(t - depart, 0.0);
	parti = clamp(chute / (defait_s * 0.6), 0.0, 1.0);
	vec3 loin = normalize(vec3(centre.x, 0.0, centre.z) + vec3(seule - 0.5, 0.0, fract(seule * 7.3) - 0.5) * 0.2 + vec3(0.0001));
	vec3 coin = VERTEX - centre;
	float a = chute * mix(4.0, 14.0, seule);
	// Une face est longue et mince : détachée, elle se ramasse en un éclat trapu.
	float ramasse = smoothstep(0.0, 0.25, parti);
	coin *= mix(vec3(1.0), vec3(1.9, 0.38, 1.9), ramasse);
	coin = vec3(coin.x * cos(a) - coin.y * sin(a), coin.x * sin(a) + coin.y * cos(a), coin.z);
	VERTEX = centre + coin * (1.0 - parti * parti) + (loin * chute * mix(0.4, 1.8, fract(seule * 13.7)) - vec3(0.0, 4.9 * chute * chute, 0.0)) / max(h, 0.1);
	VERTEX.y -= (1.0 - sortie) * 1.02;
	VERTEX *= dans_la_limite(MODEL_MATRIX[3].xyz);
	monte = VERTEX.y * h;
	feu = exp(-max(t, 0.0) * 5.0) * step(0.0, age);
	face = seule;
	grain = UV * h * vec2(0.8, 0.32) + INSTANCE_CUSTOM.y * 7.0;
}

void fragment() {
	vec4 n = texture(bruit, grain);
	float fin = texture(bruit, grain * 3.1).r;
	float rase = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	float fond = 1.0 - smoothstep(-1.2, 0.0, monte);  // sous le sol, elle se perd dans le noir
	ALBEDO = roche * mix(0.55, 1.7, face * 0.6 + n.r * 0.4) * (0.75 + 0.5 * fin) * (1.0 - fond);
	ROUGHNESS = clamp(0.28 + n.r * 0.4 + fin * 0.15, 0.0, 1.0);
	SPECULAR = 0.65 * (1.0 - fond);
	// Des veines de sa magie, le feu des fentes sur leur pied, et la braise des cassures.
	float veine = pow(n.b, 10.0) * (0.35 + 1.1 * feu);
	// À la base seulement, même au coup : plus haut, la pierre aurait l'air de plastique.
	float pied = exp(-max(monte, 0.0) * 5.5) * (0.35 + 0.9 * n.r) * max(feu, 0.45 * part * step(age, 0.0));
	EMISSION = (magie * veine_force * (rase * 0.22 + veine) + couleur * (pied * 1.1 + parti * (1.0 - parti) * 0.3)) * (1.0 - fond);
}
