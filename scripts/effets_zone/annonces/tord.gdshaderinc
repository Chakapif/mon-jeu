#include "annonce.gdshaderinc"
#include "lisere.gdshaderinc"
#include "sol_vu.gdshaderinc"
#ifdef RELIT_ECRAN
uniform sampler2D profond : hint_depth_texture, repeat_disable, filter_nearest;
#endif

uniform vec3 fond : source_color = vec3(0.01);
uniform float creuse_m = 3.0;  // profondeur de l'entonnoir juste avant le coup

varying vec2 place;
varying vec2 au_bord;  // sol_brise.gd, nappe_entiere()
varying float haut;
varying vec3 oeil;   // la caméra, dans le repère de la zone
varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place = VERTEX.xz;
	au_bord = UV2;
	haut = VERTEX.y;
	oeil = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

vec2 tourner(vec2 v, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

// Le fond de l'entonnoir, en mètres : à plat au bord, de plus en plus raide.
float creux_a(vec2 v, float monte) {
	float pres = clamp(1.0 - length(v) / (portee * 0.93), 0.0, 1.0);
	return -creuse_m * monte * pres * pres * (1.6 - 0.6 * pres);
}

// Où le regard, entré par le sol, touche la pente : le creux a une vraie profondeur.
vec3 toucher(vec3 depart, vec3 regard, float monte) {
	float pas = creuse_m * monte / max(-regard.y, 0.12) / 10.0;
	vec3 ici = depart;
	for (int i = 0; i < 10; i++) {
		vec3 apres = ici + regard * pas;
		float reste = apres.y - depart.y - creux_a(apres.xz - origine, monte);
		if (reste < 0.0) {
			float avant = ici.y - depart.y - creux_a(ici.xz - origine, monte);
			return mix(ici, apres, clamp(avant / max(avant - reste, 0.0001), 0.0, 1.0));
		}
		ici = apres;
	}
	return ici;
}

void fragment() {
	float pixel = max(length(dFdx(place)), length(dFdy(place)));
	float dedans;
	float le_long;
	mesurer_ou(place, au_bord, dedans, le_long);
	float avant = avant_la_limite(monde);
	if (avant < 0.0) {
		discard;
	}
	longer_la_limite(place, avant, dedans, le_long);
	// Le sol se creuse : le regard descend jusqu'à la pente, et tout se lit là où il touche.
	float profond_de = smoothstep(0.12, 1.0, part) * tient();
	vec3 sur = vec3(place.x, haut, place.y);
	vec3 touche = profond_de > 0.001 ? toucher(sur, normalize(sur - oeil), profond_de) : sur;
	vec2 v = touche.xz - origine;
	float r = max(length(v), 0.001);
	float bas = haut - touche.y;
	// Près du bord rien ne bouge ; plus on approche du milieu, plus ça tourne.
	float loin_du_bord = clamp(max(dedans, portee * 0.93 - r) / portee, 0.0, 1.0);
	float monte = (0.25 * smoothstep(0.0, 0.08, part) + 0.75 * part * part) * tient();
	float libre = smoothstep(0.0, 0.5, loin_du_bord);
	mat4 vers_oeil = VIEW_MATRIX * MODEL_MATRIX;
	vec3 vu = vec3(0.0);
	float sillon = 0.0;
	// Deux images décalées qui se relaient : il glisse sans jamais revenir en arrière.
	for (int i = 0; i < 2; i++) {
		float phase = fract(TIME * mix(0.3, 0.6, part * part) + float(i) * 0.5);
		float poids = 1.0 - abs(phase * 2.0 - 1.0);
		float tour = -(phase * 1.1 + 1.6 * part * part) * monte * libre * libre * 1.4 / (r / portee + 0.35);
		vec2 source = tourner(v, tour) * (1.0 + phase * 0.55 * monte * libre);
		float angle = atan(source.y, source.x) / TAU;
		float l = log(length(source) + 0.5);
		float n = textureLod(bruit, vec2(angle * 3.0 + l * 0.9, l * 0.55), clamp(log2(pixel * 60.0), 0.0, 5.0)).r;
		float m = textureLod(bruit, vec2(angle * 7.0 + l * 2.1, l * 1.3), clamp(log2(pixel * 160.0), 0.0, 6.0)).b;
		sillon += poids * (n * 0.65 + m * 0.35);
		vec3 repos = vec3(origine.x + source.x, haut, origine.y + source.y);
		vec2 uv = a_l_ecran(repos, PROJECTION_MATRIX * vers_oeil);
		vec3 couleur_ici = sol_vu(uv, pierre * (0.6 + 0.8 * n));
#ifdef RELIT_ECRAN
		// Quelqu'un se tient devant : on prend le sol d'ici, pas ses habits.
		vec4 devant = INV_PROJECTION_MATRIX * vec4(vec3(uv, textureLod(profond, clamp(uv, 0.0, 1.0), 0.0).r) * 2.0 - 1.0, 1.0);
		float cache = step((vers_oeil * vec4(repos, 1.0)).z + 0.45, devant.z / devant.w);
		couleur_ici = mix(couleur_ici, textureLod(ecran, SCREEN_UV, 0.0).rgb, cache);
#endif
		vu += poids * couleur_ici;
	}
	// Des sillons creusés dans la pierre, et un entonnoir de plus en plus noir.
	float force = monte * libre;
	float creux = smoothstep(0.62, 0.34, sillon) * smoothstep(0.0, 0.35, force);
	float crete = smoothstep(0.55, 0.78, sillon) * smoothstep(0.0, 0.35, force);
	float entonnoir = smoothstep(0.75 * portee, 0.05 * portee, r) * monte;
	float e = eclaire(place);
	// La pente : un côté à l'ombre, l'autre éclairé, et de plus en plus sombre en descendant.
	float raide = (creux_a(v * 1.04, profond_de) - creux_a(v * 0.96, profond_de)) / (0.08 * r);
	vec3 pente = normalize(vec3(-v.x / r * raide, 1.0, -v.y / r * raide));
	float jour = mix(1.0, clamp(dot(pente, normalize(vec3(0.42, 0.84, 0.35))) / 0.84, 0.15, 1.5), smoothstep(0.0, 0.3, profond_de));
	vec3 lumiere = vu * jour * exp(-bas * 0.55) * (1.0 - 0.72 * creux) * (1.0 + 0.55 * crete) * (1.0 - 0.45 * entonnoir);
	lumiere = mix(lumiere, fond, 1.0 - smoothstep(0.0, 0.1 + 0.9 * monte, r - 0.35 * monte));
	// Sa lumière court dans les sillons, et tourne avec eux ; le fond reste noir.
	float filet = smoothstep(0.5, 0.72, sillon);
	float vers_le_fond = smoothstep(0.12 * portee, 0.35 * portee, r);
	lumiere += e * smoothstep(0.0, 0.05, loin_du_bord) * (autour * (0.35 + 1.1 * filet) + lueur * 0.7 * filet * filet) * mix(0.35, 1.0, vers_le_fond);
	lumiere += mix(autour, lueur, 0.6) * e * exp(-abs(r - portee * (0.1 + 0.25 * monte)) * 3.5) * (0.3 + 0.5 * filet);
	// Un très court silence juste avant le coup : il ne reste que le bord et les filets.
	lumiere *= 1.0 - 0.45 * smoothstep(0.93, 0.975, part);
	float voile = smoothstep(0.0, 0.03, part) * tient();
	lumiere *= voile;
	poser_le_lisere(dedans, le_long, pixel, lumiere, voile);
	ALBEDO = lumiere;
	ALPHA = voile;
}
