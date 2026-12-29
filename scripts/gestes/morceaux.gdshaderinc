// Où est chaque morceau d'une dalle (dalle_en_morceaux.gd) : debout, en train de tomber, ou
// sur un îlot qui flotte. Dans le maillage, UV2.x est son numéro, UV2.y la distance à son bord.
//   vertex()   : PLACER_LE_MORCEAU, une fois VERTEX et NORMAL prêts
//   fragment() : tourner(tourne, normale) pour une normale calculée à la main.

uniform int morceaux = 0;                                   // 0 : une dalle ordinaire
uniform sampler2D etat : filter_nearest, repeat_disable;    // trois points par morceau
uniform sampler2D places : filter_nearest, repeat_disable;  // deux points par îlot
uniform float horloge = 0.0;
uniform float chute_s = 1.8;
uniform float epaisseur = 1.0;
uniform vec3 eclat_centre = vec3(0.0);
uniform float eclat = 0.0;                                  // 1 : tout s'est envolé

const int LARGE = 64;                                       // comme dans dalle_en_morceaux.gd
const int LIGNES = 3;
const float RETRAIT = 0.07;                                 // la fente autour d'un morceau annoncé : tant de son rayon
const float SOULEVE = 0.09;                                 // en mètres, au plus : les pieds du héros n'y disparaissent pas

varying flat vec4 tourne;
varying flat vec3 teinte_du_morceau;
varying flat float tombe_depuis;                            // en secondes ; 0 : debout
varying flat float allume;                                  // de 0 à 1 : il va tomber
varying flat float contour;                                 // de 0 à 1 : une tranche au contour de ce qui va tomber

vec3 tourner(vec4 q, vec3 v) {
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

vec4 tour(vec3 axe, float angle) {
	return vec4(normalize(axe) * sin(angle * 0.5), cos(angle * 0.5));
}

// D'abord b, puis a.
vec4 enchainer(vec4 a, vec4 b) {
	return vec4(a.w * b.xyz + b.w * a.xyz + cross(a.xyz, b.xyz), a.w * b.w - dot(a.xyz, b.xyz));
}

float annonce_de(float numero) {
	int i = int(numero + 0.5);
	return morceaux == 0 ? 0.0 : texelFetch(etat, ivec2(i % LARGE, (i / LARGE) * LIGNES + 2), 0).r;
}

void placer_le_morceau(inout vec3 point, inout vec3 normale, vec2 qui, mat4 modele, vec3 oeil, out vec4 q, out vec3 teinte, out float temps) {
	q = vec4(0.0, 0.0, 0.0, 1.0);
	teinte = vec3(0.0);
	temps = 0.0;
	if (morceaux == 0) {
		return;
	}
	int i = int(qui.x + 0.5);
	ivec2 ou = ivec2(i % LARGE, (i / LARGE) * LIGNES);
	vec4 e = texelFetch(etat, ou, 0);                       // début de sa chute (-1 : debout), îlot, milieu
	vec4 f = texelFetch(etat, ou + ivec2(0, 1), 0);         // couleur de son secteur, un hasard
	teinte = f.rgb;
	vec3 milieu = vec3(e.z, -epaisseur * 0.5, e.w);
	vec3 axe = vec3(sin(f.a * 40.0), 0.25 * cos(f.a * 71.0), cos(f.a * 40.0));
	temps = e.x < 0.0 ? 0.0 : max(horloge - e.x, 0.0);
	vec3 deplace = vec3(0.0);
	if (temps > chute_s) {
		point = milieu;                                     // il n'en reste rien à dessiner
		return;
	}
	// Annoncé, il se décolle de ses voisins, se soulève de travers et tremble. L'image seule :
	// la collision, elle, ne bouge pas.
	vec4 leve = vec4(0.0, 0.0, 0.0, 1.0);
	float part = smoothstep(0.1, 0.9, texelFetch(etat, ou + ivec2(0, 2), 0).r);
	if (part > 0.0) {
		float tremble = 0.6 * sin(TIME * 53.0 + f.a * 90.0) + 0.4 * sin(TIME * 37.0 + f.a * 170.0);
		point.xz = milieu.xz + (point.xz - milieu.xz) * (1.0 - RETRAIT * part);
		leve = tour(vec3(sin(f.a * 63.0), 0.0, cos(f.a * 63.0)), part * (0.025 + 0.055 * fract(f.a * 7.3) + 0.006 * tremble));
		deplace.y = part * (0.01 + SOULEVE * fract(f.a * 19.7) + 0.006 * tremble);
	}
	if (temps > 0.0) {
		// Il se décroche, bascule, puis tombe vers le bas du monde, même d'une dalle à l'envers.
		vec3 bas = normalize((vec4(0.0, -1.0, 0.0, 0.0) * modele).xyz);
		q = enchainer(tour(axe, (0.35 + 0.9 * f.a) * temps + (0.5 + f.a) * temps * temps), leve);
		deplace += bas * (0.12 * smoothstep(0.0, 0.12, temps) + 9.0 * temps * temps);
		// Il passe tout près de la caméra : il rétrécit, sinon il boucherait la vue.
		float loin = distance((modele * vec4(milieu + deplace, 1.0)).xyz, oeil);
		point = milieu + (point - milieu) * smoothstep(1.8, 4.0, loin);
	} else if (eclat > 0.0) {
		vec3 vers = milieu - eclat_centre;
		float retard = min(length(vers) / 60.0, 0.5);
		part = clamp((eclat - retard) / (1.0 - retard), 0.0, 1.0);
		vec3 ailleurs = vec3(sin(f.a * 91.0), sin(f.a * 57.0), cos(f.a * 113.0));
		q = tour(axe + ailleurs, (2.0 + 4.0 * f.a) * part * part);
		deplace = (normalize(vers + vec3(0.001)) + ailleurs * 0.4) * (20.0 + 25.0 * f.a) * part * part;
	} else {
		q = leve;
	}
	point = tourner(q, point - milieu) + milieu + deplace;
	int ilot = int(e.y + 0.5);
	if (ilot > 0) {
		vec4 porte = texelFetch(places, ivec2(0, ilot), 0);
		point = tourner(porte, point) + texelFetch(places, ivec2(1, ilot), 0).xyz;
		q = enchainer(porte, q);
	}
	normale = tourner(q, normale);
}

// Un « varying » ne se remplit que dans vertex() : d'où ces quelques lignes toutes faites.
#define PLACER_LE_MORCEAU { \
	vec3 point_ = VERTEX; \
	vec3 normale_ = NORMAL; \
	vec4 q_; \
	vec3 teinte_; \
	float temps_; \
	placer_le_morceau(point_, normale_, UV2, MODEL_MATRIX, CAMERA_POSITION_WORLD, q_, teinte_, temps_); \
	VERTEX = point_; \
	NORMAL = normale_; \
	tourne = q_; \
	teinte_du_morceau = teinte_; \
	tombe_depuis = temps_; \
	allume = annonce_de(UV2.x); \
	contour = UV.x * annonce_de(UV.y); \
}
