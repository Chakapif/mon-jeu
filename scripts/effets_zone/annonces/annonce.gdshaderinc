// Ce que partagent les annonces : où est le bord exact de la zone, et où en est chaque
// morceau du sol. L'annonce ne remplit rien : c'est le sol qui travaille, de plus en plus
// fort jusqu'au coup, d'abord près de celui qui frappe. Tout est dans le repère de la dalle.

#include "relief.gdshaderinc"
#include "limite.gdshaderinc"

const float RETOMBE_S = 0.4;  // après le coup, si le sol a tenu

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec4 bords[48];      // un plan par bord : normale (x, z), distance, n° de zone
uniform vec2 longs[48];      // le long de ce bord : son début, et ce qui le précède
uniform int nombre = 0;
uniform vec3 disque = vec3(0.0, 0.0, -1.0);  // un seul rond : son milieu et son rayon ; négatif : non
uniform bool par_morceaux = false;  // le bord est irrégulier : le maillage le mesure (UV2)
uniform float tour_m = 10.0; // longueur du contour
uniform vec2 origine;        // d'où vient le coup
uniform float depart_m = 0.0;    // de là au point le plus proche de la zone
uniform float portee = 10.0;     // et au plus loin
uniform float bout_m = 1000.0;   // une zone qui s'allonge ou se raccourcit : rien au-delà (orbe.gd)
uniform float rond_m = 0.0;  // les angles s'arrondissent, vers le dedans : 5 cm pour 0.2
uniform vec3 lueur : source_color = vec3(0.3, 0.35, 0.5);  // la lumière de ce boss, au plus vif
uniform vec3 autour : source_color = vec3(0.12, 0.14, 0.2);  // et sur la pierre, plus loin
uniform float rayonne = 0.0;  // de 0 à 1 : elle sort des fentes et éclaire la pierre autour
uniform float fige = 0.0;     // de 0 à 1 : le sol fige en croûte noire, comme de la lave qui refroidit
uniform float garde_bord_m = 0.0;  // près du bord, rien ne se lève : son trait reste à découvert
uniform float part = 0.0;
uniform float age = -1.0;    // secondes depuis le coup ; négatif : pas encore

// Une croûte de basalte : son grain, et ses plis d'un côté à l'ombre, de l'autre au jour.
vec3 basalte(vec2 p, vec3 teinte) {
	float n = texture(bruit, p * 0.31).r;
	float m = texture(bruit, p * 1.27 + (n - 0.5) * 0.15).b;
	float h = 0.62 * n + 0.38 * m;
	float pli = clamp((dFdx(h) - dFdy(h)) * 7.0, -1.0, 1.0);
	return teinte * max(0.35 + 1.25 * h + 0.6 * pli, 0.1);
}

// Mètres jusqu'au bord (négatif dehors), et place le long du contour.
void mesurer(vec2 p, out float dedans, out float le_long) {
	if (disque.z > 0.0) {  // sans passer ses quarante-huit bords en revue, à chaque pixel
		vec2 v = p - disque.xy;
		dedans = disque.z - length(v);
		le_long = (atan(v.y, v.x) + PI) * disque.z;
		return;
	}
	dedans = -1e6;
	le_long = 0.0;
	float ici = 1e6;
	int pres = 0;
	for (int i = 0; i < nombre; i++) {
		float d = bords[i].z - dot(bords[i].xy, p);
		float coin = max(rond_m - abs(d - ici), 0.0);
		if (d < ici) {
			ici = d;
			pres = i;
		}
		ici -= coin * coin * 0.25 / max(rond_m, 0.001);
		if (i == nombre - 1 || bords[i + 1].w != bords[i].w) {
			if (ici > dedans) {
				dedans = ici;
				le_long = dot(vec2(-bords[pres].y, bords[pres].x), p) - longs[pres].x + longs[pres].y;
			}
			ici = 1e6;
		}
	}
}

// Pareil, pour un maillage du sol : ses morceaux donnés tels quels portent la mesure.
void mesurer_ou(vec2 p, vec2 portee_par_le_sol, out float dedans, out float le_long) {
	if (par_morceaux) {
		dedans = portee_par_le_sol.x;
		le_long = portee_par_le_sol.y;
	} else {
		mesurer(p, dedans, le_long);
	}
}

// Pour ce qui se dresse sur le contour : 1 s'il est caché dans une autre zone. Une seule
// zone, le cas de presque tous les coups : rien à mesurer, et c'est le plus cher.
float entre_deux_zones(vec2 p) {
	if (par_morceaux || nombre == 0 || disque.z > 0.0 || bords[nombre - 1].w == bords[0].w) {
		return 0.0;
	}
	float dedans;
	float le_long;
	mesurer(p, dedans, le_long);
	return step(0.06, dedans);
}

// Et le bord de l'arène, s'il passe avant.
void longer_la_limite(vec2 p, float avant, inout float dedans, inout float le_long) {
	if (avant < dedans) {
		dedans = avant;
		le_long = p.x * 0.8 + p.y * 0.6;
	}
}

// 1 pendant l'annonce ; si le sol a tenu, tout retombe après le coup.
float tient() {
	float reste = 1.0 - clamp(age / RETOMBE_S, 0.0, 1.0);
	return reste * reste * (3.0 - 2.0 * reste);
}

// Toute la zone bouge dès le début du délai, puis de plus en plus. De 0 à 1.
float travail_a(float loin) {
	float gagne = clamp(part * 1.45 - loin * 0.4, 0.0, 1.05);
	float dans = step(mix(depart_m, portee, loin), bout_m);
	return (0.3 * smoothstep(0.0, 0.05, part) + 0.7 * gagne * gagne) * tient() * dans;
}

// La lumière est là dès la première image : c'est elle qui montre la zone au premier regard.
float allume_a(float loin) {
	float dans = step(mix(depart_m, portee, loin), bout_m);
	float bat = 0.88 + 0.12 * sin(TIME * 7.0 - loin * 14.0);
	return smoothstep(0.0, 0.04, part) * (0.6 + 0.4 * part) * bat * tient() * dans;
}

float allume(vec2 p) {
	return allume_a(clamp((length(p - origine) - depart_m) / max(portee - depart_m, 0.01), 0.0, 1.0));
}

// Celle du boss : certains n'en ont pas.
float eclaire(vec2 p) {
	return rayonne * allume(p);
}

float travail(vec2 p) {
	return travail_a(clamp((length(p - origine) - depart_m) / max(portee - depart_m, 0.01), 0.0, 1.0));
}

float loin_du_bord(float dedans) {
	return garde_bord_m > 0.0 ? smoothstep(garde_bord_m * 0.3, garde_bord_m, dedans) : 1.0;
}

// Où en est un morceau, selon son tirage : ils lâchent l'un après l'autre, d'un coup sec.
float lache(vec2 p, float tirage) {
	float seuil = 0.18 + 0.72 * fract(tirage * 7.31);
	return smoothstep(seuil, seuil + 0.12, travail(p));
}
