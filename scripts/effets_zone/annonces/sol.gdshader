// Le sol qui prévient, vu de dessus : il se fend, noircit, se couvre de la matière du boss.
// Le maillage est exactement le sol frappé (sol_brise.gd). UV.x : distance au bord de son
// morceau ; UV.y : son tirage. Une seule touche de couleur, le liseré du bord.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "annonce.gdshaderinc"
#include "matiere.gdshaderinc"
#include "lisere.gdshaderinc"

uniform float fend_m = 0.12;      // largeur des fentes juste avant le coup
uniform float noircit = 0.3;      // le sol se couvre de suie
uniform float vibre = 0.0;        // des rides fines et serrées, comme du sable sur un tambour
uniform float affaisse = 0.0;     // chaque morceau se creuse en cuvette
uniform float griffes = 0.0;      // trois ombres se resserrent au milieu
uniform float aspire = 0.0;       // la poussière file en traînées le long de Z, vers lui
uniform vec3 poudre : source_color = vec3(0.3);
uniform bool souleve = false;     // des morceaux se lèvent (plaques.gdshader) : dessous, le vide
uniform float trace_s = 0.0;      // après le coup, il reste fendu et noirci aussi longtemps

varying vec2 place;
varying vec2 au_bord;  // sol_brise.gd, nappe_entiere()
varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place = VERTEX.xz;
	au_bord = UV2;
	VERTEX.y += sol_a(place);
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
	vec4 gros = grain(place, 0.13, pixel);
	vec4 fin = grain(place, 0.62, pixel);
	float w = travail(place);
	if (trace_s > 0.0 && age >= 0.0) {
		w = max(w, 0.95 * (1.0 - smoothstep(0.55, 1.0, age / trace_s)));
	}
	float libre = souleve ? lache(place, UV.y) * loin_du_bord(dedans) : 0.0;

	// Parer, par la matière : près du bord, c'est l'or qui brûle au fond des fentes, même chez
	// un boss sans fentes ni lumière. La sienne recule vers le milieu. Coupé net : mêlées, les
	// deux feraient du rose.
	float en_or = geste == PARER ? veines_or * smoothstep(-0.06, 0.06, eclaire_m * (0.55 + 0.9 * gros.r) - dedans) : 0.0;
	vec3 vive = mix(lueur, lisere_vif, en_or);
	vec3 diffuse = mix(autour, lisere * 0.6, en_or);
	float fend = max(fend_m, 0.05 * en_or);

	// Les fentes : un trait brisé, noir jusqu'au fond, au bord ébréché. Certaines bâillent,
	// d'autres restent des cheveux : des fentes toutes pareilles feraient un carrelage.
	float cote = UV.x + (fin.r - 0.5) * 0.2 * smoothstep(0.0, 0.12, UV.x) + (fin.g - 0.4) * 0.05;
	float ouverte = fend * 0.5 * w * (0.08 + 2.2 * smoothstep(0.38, 0.7, gros.r));
	float fente = (1.0 - smoothstep(ouverte * 0.7, ouverte + pixel, cote)) * step(0.001, fend) * step(0.001, w);
	float ebreche = (1.0 - smoothstep(ouverte, ouverte + 0.05 + pixel, cote)) * step(0.001, fend) - fente;

	// La suie part des fentes et du bord, puis gagne.
	float suie = noircit * w * smoothstep(0.75, 0.25, fin.r * 0.45 + gros.r * 0.85 - 0.2 * exp(-UV.x * 7.0) - 0.35 * w);
	float voile = clamp(suie, 0.0, 0.92);
	vec3 lumiere = fond * voile;

	// Il fige : une croûte gagne par plaques, tout de suite, et couvre ce qui brillait.
	if (fige > 0.0) {
		float prise = fige * smoothstep(0.0, 0.18, w * 1.5 - 0.35 * gros.r - 0.12 * fin.r);
		lumiere = mix(lumiere, basalte(place, depot), prise);
		voile = max(voile, 0.97 * prise);
	}

	// La matière du boss, plus serrée contre les fentes.
	float pres = max(exp(-UV.x * 7.0), exp(-max(dedans, 0.0) * 4.0));
	float d = motif(depot_motif, place, le_long, dedans, pres, pixel);
	float pli = clamp((dFdx(d) - dFdy(d)) * 1.4, -1.0, 1.0);
	float couvre = d * depot_force * smoothstep(0.05, 0.7, w + 0.4 * pres * w);
	lumiere = mix(lumiere, depot * (0.62 + 0.3 * d + 0.3 * pli) * couvre, couvre);
	voile = max(voile, couvre);

	// Il vibre : les grains se rangent en rides fines, qui sautent d'une place à l'autre.
	if (vibre > 0.0) {
		float saccade = floor(TIME * 14.0) * 0.37;
		float ride = sin(length(place - origine) * 24.0 + gros.r * 30.0 + 1.2 * sin(saccade * 9.0)) * smoothstep(0.35, 0.65, fin.b);
		float forte = vibre * w * (1.0 - smoothstep(0.05, 0.16, pixel));
		lumiere += (vec3(0.16) + autour * rayonne * 0.6) * max(ride, 0.0) * forte * (0.4 + fin.r) * (1.0 - voile * 0.6);
		voile = max(voile, 0.55 * forte * max(-ride, 0.0));
	}
	// Il s'affaisse : une pente à l'ombre, l'autre éclairée, et le fond plus sombre.
	if (affaisse > 0.0) {
		float creuse = affaisse * w * smoothstep(0.0, 0.45, UV.x);
		vec2 sens = vec2(dFdx(UV.x), -dFdy(UV.x)) / pixel;
		voile = max(voile, creuse * clamp(0.45 + 0.5 * dot(sens, vec2(0.6, 0.8)), 0.0, 0.8));
		lumiere += depot * creuse * 0.35 * max(-dot(sens, vec2(0.6, 0.8)), 0.0);
	}
	// Tout file vers lui, en traînées qui se resserrent en arrivant.
	if (aspire > 0.0) {
		vec2 v = place - origine;
		float x = v.x / mix(0.4, 1.0, smoothstep(0.0, 5.0, v.y));
		float lente = textureLod(bruit, vec2(x * 0.33, v.y * 0.035 + TIME * 0.22), max(log2(pixel * 60.0), 0.0)).b;
		float vite = textureLod(bruit, vec2(x * 0.71 + 0.37, v.y * 0.05 + TIME * 0.6), max(log2(pixel * 120.0), 0.0)).b;
		float trainee = mix(lente, vite, 0.35 + 0.4 * part);
		float forte = aspire * max(w, eclaire(place) * mix(1.6, 1.0, part));
		float sombre = forte * 0.95 * smoothstep(0.55, 0.2, trainee);
		float claire = forte * 0.95 * smoothstep(0.52, 0.85, trainee);
		voile = max(voile, sombre);
		lumiere = mix(lumiere, mix(poudre, mix(autour, lueur, 0.7) * 1.25, rayonne) * claire, claire);
		voile = max(voile, claire);
	}
	// L'ombre de ce qui va tomber, d'abord floue et large, puis nette.
	if (griffes > 0.0) {
		vec2 vers = place - origine;
		float bande = abs(vers.x + 0.12 * vers.y * vers.y / portee);
		float ongle = min(bande, abs(bande - portee * 0.32));
		float bout = 1.0 - smoothstep(portee * 0.4, portee * 0.8, abs(vers.y));
		float flou = mix(0.55, 0.07, part);
		voile = max(voile, griffes * (0.3 + 0.55 * part) * tient() * bout * (1.0 - smoothstep(0.03, 0.05 + flou, ongle)));
	}

	// Au fond des fentes, et sous les morceaux qui se lèvent : le vide de ce boss.
	float trou = max(fente, 0.94 * libre);
	float filets = motif(fil_motif, place + vec2(0.0, 0.35), le_long, dedans, 1.0, pixel) * fil_force * (0.35 + 0.65 * w);
	vec3 creux = fond * (0.1 + 1.1 * fin.r * (0.4 + gros.r));  // de la terre remuée, pas un aplat
	lumiere = mix(lumiere, creux + fil * filets, trou) + vec3(0.10, 0.10, 0.11) * ebreche * w * (1.0 - trou);
	voile = mix(voile, 0.97, trou);

	// La lumière du boss : vive au bord des fentes, elle s'étale sur la pierre autour. Le fond
	// d'une fente large reste noir.
	float e = allume(place) * max(rayonne, en_or);
	if (e > 0.0) {
		float ecart = max(cote - ouverte, 0.0) * step(0.001, fend) + 0.5 * step(fend, 0.001);
		float court = 0.55 + 0.9 * textureLod(bruit, place * 0.11 - vec2(TIME * 0.12, TIME * 0.07), 1.0).r;
		float arete = 1.0 - smoothstep(0.0, 0.03 + pixel, abs(cote - ouverte));
		float pres_de = 0.55 * exp(-ecart * 14.0);
		float loin_de = 1.15 * exp(-ecart * 4.2);
		float dedans_du_trou = exp(-max(UV.x, 0.0) * mix(26.0, 5.0, libre));
		vec3 pierre_eclairee = (vive * pres_de + diffuse * loin_de) * (0.55 + 0.75 * fin.r);
		// Loin des fentes la pierre va au noir : c'est lui qui fait briller le reste.
		float nuit = 0.6 * e * smoothstep(0.05, 0.5, ecart) * step(0.001, fend) * (1.0 - trou);
		lumiere *= 1.0 - nuit;
		voile = max(voile, nuit);
		lumiere += e * court * (mix(pierre_eclairee, mix(diffuse, vive, 0.4) * dedans_du_trou, trou)
			+ vive * arete * (1.0 - libre) * step(0.001, fend) * 0.85);
	}

	poser_le_lisere(dedans, le_long, pixel, lumiere, voile);
	ALBEDO = lumiere;
	float dans = step(-0.001, dedans);
	ALBEDO *= dans;
	// Le coup est passé : le bord exact n'a plus rien à dire, la trace s'effrite au hasard.
	if (trace_s > 0.0 && age >= 0.0) {
		float ronge = smoothstep(0.0, 0.5, dedans - 1.1 * gros.r * smoothstep(0.05, 0.4, age) + 0.25);
		dans *= mix(1.0, ronge, smoothstep(0.0, 0.25, age));
		ALBEDO = lumiere * dans;
	}
	ALPHA = clamp(voile, 0.0, 1.0) * dans;
}
