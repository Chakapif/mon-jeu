// Le mur de feu posé sur l'eau : elle frémit, puis se soulève en grosses bulles, puis retombe.
// Mêmes tuiles que sillon.gdshader (mur.gd) et même bord : là où il passe, l'eau brûle.
// Le relief est une fonction de la place (haut_de_l_eau) : la même pose les sommets et donne la
// lumière, pixel par pixel. Calculée sur les triangles, l'eau avait l'air de glace pilée.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float part = 0.0;       // l'annonce, de 0 à 1
uniform float temps = -10.0;    // secondes depuis le premier feu ; négatif : pas encore
uniform float force = 1.0;      // 1 : elle bout ; 0 : elle est retombée
float tient() { return force; }
#include "res://scripts/effets_zone/annonces/lisere.gdshaderinc"
#include "bord.gdshaderinc"

uniform vec3 eau : source_color = vec3(0.05, 0.12, 0.14);
uniform vec3 ecume : source_color = vec3(0.8, 0.88, 0.85);
uniform vec3 feu : source_color = vec3(0.17, 0.54, 0.4);  // sous l'eau
uniform float bouillon_m = 0.6;

const float DEHORS = 0.6;

varying vec3 monde;
varying float moitie;   // mètres jusqu'au bord exact, côtés et bouts ; négatif dehors
varying float bout;     // 0 : elle frémit ; 1 : elle bout

vec2 hasard(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5);
}

// Une bulle par case, qui gonfle puis crève. x : son dos, de 0 à 1 ; y : l'anneau qu'elle laisse.
vec2 bulles(vec2 p, float par_m, float vitesse) {
	vec2 q = p * par_m;
	vec2 g = floor(q);
	vec2 h = hasard(g);
	float t = TIME * vitesse * (0.6 + 0.8 * h.x) + h.y * 9.0;
	float vie = fract(t);
	vec2 ou = 0.5 + 0.2 * (hasard(g + floor(t) * 7.0) - 0.5);
	float r = 0.16 + 0.24 * sqrt(vie);
	float d = length(q - g - ou) / r;
	float dos = sqrt(max(1.0 - d * d, 0.0)) * smoothstep(0.0, 0.25, vie) * (1.0 - smoothstep(0.82, 0.92, vie));
	float anneau = smoothstep(0.35, 0.0, abs(d - 1.0)) * smoothstep(0.8, 0.92, vie) * (1.0 - smoothstep(0.95, 1.0, vie));
	return vec2(dos, anneau);
}

// Mètres au-dessus du lac. Plate au bord : il reste lisible.
float haut_de_l_eau(vec2 p, float combien, float loin_du_bord) {
	float houle = textureLod(bruit, p * 0.13 + vec2(TIME * 0.12, -TIME * 0.09), 1.0).r;
	float vif = textureLod(bruit, p.yx * 0.29 - vec2(TIME * 0.21, TIME * 0.17), 1.0).b;
	float grosses = bulles(p, 0.62, 0.75).x;
	float moyennes = bulles(p + 3.7, 1.25, 1.1).x;
	float h = bouillon_m * (0.75 * smoothstep(0.3, 0.75, houle * 0.6 + vif * 0.4) + 0.85 * grosses + 0.35 * moyennes);
	float fremit = 0.05 * bulles(p, 2.4, 1.3).x;
	return (h * combien + fremit * part * force) * smoothstep(0.0, 1.1, loin_du_bord);
}

void vertex() {
	float la = length(mix(MODEL_MATRIX[2].xyz, MODEL_MATRIX[3].xyz, 0.5) - mix(MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xyz, 0.5));
	la = max(la, 0.1);
	// Un bout libre (INSTANCE_CUSTOM.z et .w) déborde lui aussi, pour ne pas finir coupé droit.
	float x = mix(-INSTANCE_CUSTOM.z * DEHORS / la, 1.0 + INSTANCE_CUSTOM.w * DEHORS / la, VERTEX.x);
	vec3 a = mix(MODEL_MATRIX[0].xyz, MODEL_MATRIX[2].xyz, x);
	vec3 b = mix(MODEL_MATRIX[1].xyz, MODEL_MATRIX[3].xyz, x);
	float large = length(b.xz - a.xz);
	float travers = VERTEX.z + (VERTEX.z * 2.0 - 1.0) * DEHORS / max(large, 0.1);
	vec3 p = mix(a, b, travers);
	moitie = (1.0 - abs(travers * 2.0 - 1.0)) * large * 0.5;
	moitie = min(moitie, INSTANCE_CUSTOM.z > 0.5 ? x * la : 99.0);
	moitie = min(moitie, INSTANCE_CUSTOM.w > 0.5 ? (1.0 - x) * la : 99.0);
	bout = smoothstep(0.0, 0.8, temps - mix(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, clamp(x, 0.0, 1.0))) * force;
	p.y += 0.05 + haut_de_l_eau(p.xz, bout, moitie);
	monde = p;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz * 0.995;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

void fragment() {
	float pixel = max(length(dFdx(monde.xz)), length(dFdy(monde.xz)));
	vec2 p = monde.xz;
	float e = max(0.06, pixel);
	float ici = haut_de_l_eau(p, bout, moitie);
	vec2 pente = vec2(haut_de_l_eau(p + vec2(e, 0.0), bout, moitie), haut_de_l_eau(p + vec2(0.0, e), bout, moitie)) - ici;
	vec4 gros = texture(bruit, p * 0.12);
	vec4 moyen = texture(bruit, p * 0.31 + 0.2);
	vec4 maille = texture(bruit, p * 0.052 + 0.045 * vec2(gros.r, moyen.r));
	// De petites rides par-dessus, pour que les dos ne soient pas lisses comme du verre.
	vec2 rides = vec2(texture(bruit, p * 0.55 + vec2(TIME * 0.19, 0.0)).r, texture(bruit, p.yx * 0.55 - vec2(0.0, TIME * 0.16)).r) - 0.5;
	vec3 n = normalize(vec3(-pente.x / e - rides.x * 0.35, 1.0, -pente.y / e - rides.y * 0.35));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// L'écume : aux crêtes et là où une bulle vient de crever, déchirée par le bruit.
	float dechire = texture(bruit, p * 0.7 + vec2(TIME * 0.11, -TIME * 0.14)).g;
	float crete = smoothstep(0.8, 1.25, ici / max(bouillon_m, 0.01));
	float anneaux = max(bulles(p, 0.62, 0.75).y, bulles(p + 3.7, 1.25, 1.1).y) * bout;
	float fremit = bulles(p, 2.4, 1.3).y * part * force * (1.0 - bout);
	float mousse = clamp((crete * bout + anneaux) * smoothstep(0.38, 0.6, dechire) + fremit * 0.6, 0.0, 1.0);
	float dedans = smoothstep(-0.1, 0.35, moitie);
	float a = dedans * max(max(0.45 * part, 0.94 * bout) * force, mousse * 0.9);
	// Le feu passe dessous : il éclaire l'eau de l'intérieur, plus fort où elle se soulève.
	float veines = smoothstep(0.42, 0.72, texture(bruit, p * 0.17 + vec2(TIME * 0.31, TIME * 0.12)).r * 0.6 + moyen.b * 0.4);
	float dessous = (veines * 0.8 + 0.35 * smoothstep(0.1, 0.8, ici)) * bout * (1.0 - mousse) * smoothstep(0.1, 1.2, moitie);
	vec3 lueur = vec3(0.0);
	float avant = a;
	poser_le_bord(bord_brise(moitie, maille, moyen.b), (p.x + p.y) * 1.3, maille.g * 0.85 + (moyen.b - 0.45) * 0.22, p, pixel, lueur, a);
	ALBEDO = mix(eau * 0.55, ecume, mousse) * avant / max(a, 0.001);
	ROUGHNESS = mix(0.12, 0.8, mousse);
	SPECULAR = mix(0.6, 0.2, mousse);
	EMISSION = lueur * 1.1 + feu * dessous * 0.9;
	ALPHA = clamp(a, 0.0, 1.0);
}
