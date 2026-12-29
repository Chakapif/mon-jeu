shader_type spatial;
// Le sol du Néant : une pierre de cendre en strates. Près d'un trou elle se défait en miettes,
// et sa poussière coule lentement vers le vide. Le bord des trous est toujours violet.
// Tout est dans le repère de la dalle : quand elle se retourne, sa matière la suit. Et un
// morceau qui tombe ou qui flotte (dalle_en_morceaux.gd) emporte la sienne.

#include "res://scripts/gestes/morceaux.gdshaderinc"

uniform sampler2D sol : filter_linear_mipmap_anisotropic, repeat_enable;          // joint des miettes, hasard, arêtes, étage
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;       // pentes, nuage, grain
uniform sampler2D sable : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sable_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;      // du tour et du dessous
uniform sampler2D roche_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bords : filter_linear, repeat_disable;      // bords_dalle.gd
uniform float etendue = 52.0;
uniform float portee_bord = 1.6;
// Les réglages : « sol » dans decor.json.
uniform vec3 pierre : source_color = vec3(0.40, 0.39, 0.375);
uniform vec3 couleur_bord : source_color = vec3(0.70, 0.42, 1.0);
uniform vec3 couleur_vide : source_color = vec3(0.38, 0.22, 0.62);
uniform vec3 couleur_roche : source_color = vec3(0.16, 0.155, 0.17);
uniform vec3 couleur_annonce : source_color = vec3(0.56, 0.235, 0.94);   // tout au fond des fentes, avant la chute
uniform vec3 couleur_braise : source_color = vec3(0.847, 0.337, 0.11);   // et plus haut
uniform float force_bord = 1.0;
uniform float effrite_m = 1.45;          // jusqu'où un trou défait la pierre
// La lumière du secteur d'un élément ; noir : aucun élément ici. Une dalle en morceaux la donne
// morceau par morceau.
uniform vec3 element : source_color = vec3(0.0);

const float COTE = 52.0;                 // l'image du sol, en mètres : elle se répète sans couture, quelle que soit la dalle
const float CARREAU_SABLE = 2.3;
const float COTE_FIN = 11.0;             // la même image, cinq fois plus serrée et de travers : les fissures fines
const mat2 TRAVERS = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));

varying vec3 ici;
varying vec3 normale_ici;

float distance_au_vide(vec2 m) {
	return texture(bords, m / etendue + 0.5).r * portee_bord;
}

void vertex() {
	ici = VERTEX;
	normale_ici = NORMAL;
	PLACER_LE_MORCEAU
}

void fragment() {
	vec3 n = normalize(normale_ici);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	if (n.y <= 0.5) {
		// Une roche noire. Le violet ne vit que dans ses fentes, et en un trait mince tout en haut.
		vec3 cote = abs(n);
		vec2 p = cote.y > 0.5 ? ici.xz : (cote.x > cote.z ? ici.zy : ici.xy);
		vec3 bosse = texture(roche_relief, p * 0.42).rgb * 2.0 - 1.0;
		if (morceaux > 0) {
			// Des facettes : une roche arrachée n'a rien de rond.
			NORMAL = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
			NORMAL *= sign(dot(NORMAL, -VERTEX));
		}
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bosse.xy, 0.0, 0.0)).xyz * 0.7);
		// Ce rendu ne convertit les couleurs qu'après fragment() : l'image se lit telle quelle, et la
		// somme de ses trois couleurs va de 0,26 à 0,46. La borne garde la roche noire.
		float caillou = clamp(2.8 * dot(texture(roche, p * 0.42).rgb, vec3(1.0)) - 0.15, 0.25, 1.4);
		ALBEDO = couleur_roche * caillou;
		float veine = texture(bruit, vec2(ici.x + ici.z, ici.y) * vec2(0.09, 0.07)).b;
		float fente = smoothstep(0.022, 0.004, abs(veine - 0.5)) * exp(ici.y * 0.45);
		ALBEDO *= 1.0 - 0.7 * fente;
		EMISSION = couleur_bord * force_bord * (0.55 * fente + 0.5 * smoothstep(-0.05, 0.0, ici.y) * (1.0 - step(0.5, cote.y)));
		// Il va tomber : dans la fente qui s'ouvre, la braise, puis le vide tout au fond.
		if (max(allume, contour) > 0.0) {
			float chaud = smoothstep(0.1, 0.7, max(allume, contour)) * exp(-2.5 * tombe_depuis);
			float couve = texture(bruit, vec2(ici.x + ici.z, ici.y * 0.5) * 0.35 + vec2(0.0, TIME * 0.05)).b;
			vec3 feu = mix(couleur_braise, couleur_annonce * 0.8, smoothstep(0.55, 1.25, -ici.y));
			EMISSION = mix(EMISSION, feu * (0.30 + 1.2 * couve * couve), chaud * smoothstep(0.02, 0.22, -ici.y) * (1.0 - 0.8 * step(0.5, cote.y)));
			// Au contour, la braise monte jusqu'en haut du bord qui dépasse, à la place du trait
			// violet : de loin et de côté, un fil inégal dit où ça s'arrête. De près, il s'affine, son
			// bas se ronge, et la roche reparaît dessous : sinon c'est un ruban de couleur unie.
			float de_loin = smoothstep(5.0, 15.0, length(VERTEX));
			float ronge = texture(bruit, vec2(ici.x + ici.z, ici.y * 0.3) * 0.9 + vec2(0.0, TIME * 0.03)).r;
			float haut = mix(0.05 + 0.22 * smoothstep(0.35, 0.65, ronge), 0.55, de_loin);
			float vif = 0.35 + 0.65 * smoothstep(0.35, 0.60, couve + 0.25 * texture(bruit, vec2(ici.x - ici.z, ici.y) * 1.3).r);
			float fil = smoothstep(0.1, 0.5, contour) * exp(-2.5 * tombe_depuis) * smoothstep(haut, haut * 0.2, -ici.y) * (1.0 - step(0.5, cote.y));
			EMISSION *= mix(mix(1.0, caillou, 0.85), 1.0, de_loin);
			EMISSION = mix(EMISSION, couleur_braise * (1.0 + 1.1 * vif) + vec3(0.25, 0.13, 0.03) * vif * vif, fil * (0.35 + 0.65 * vif));
		}
	} else {
		vec2 m = ici.xz;
		float clair = dot(texture(sable, m / CARREAU_SABLE).rgb, vec3(0.3, 0.5, 0.2));
		vec2 uv = m / COTE + 0.5;
		vec4 c = texture(sol, uv);
		vec4 q = texture(relief, uv);
		vec2 grain = texture(sable_relief, m / CARREAU_SABLE).rg * 2.0 - 1.0;
		// De près : des fissures fines, des éclats partis, et le relief d'une roche.
		vec4 fin = texture(sol, TRAVERS * m / COTE_FIN);
		vec2 roc = (texture(roche_relief, TRAVERS * m * 0.31).rg * 2.0 - 1.0) * TRAVERS;
		float parti = smoothstep(0.74, 0.80, fin.g) * smoothstep(0.04, 0.16, fin.r);
		float d = distance_au_vide(m);
		// Vers le vide : la pente de la distance au bord.
		float e = 0.35;
		vec4 autour = vec4(distance_au_vide(m - vec2(e, 0.0)), distance_au_vide(m + vec2(e, 0.0)),
			distance_au_vide(m - vec2(0.0, e)), distance_au_vide(m + vec2(0.0, e)));
		vec2 fuite = vec2(autour.x - autour.y, autour.z - autour.w) / (2.0 * e);
		// Rien que du vide tout autour : ce morceau est tombé, seul son tour luit encore, un peu.
		float luit = 1.0;
		if (tombe_depuis > 0.0) {
			luit = 0.35 * exp(-2.0 * tombe_depuis);
			d = UV2.y;
			fuite = vec2(0.0);
		} else if (d + dot(autour, vec4(1.0)) < 0.01) {
			d = 0.45;
		}
		// Chaque miette cède à sa distance : elle s'enfonce, puis il n'en reste que l'ombre.
		float usure = 1.0 - d / effrite_m;
		float cede = smoothstep(c.g * 1.15 - 0.10, c.g * 1.15 + 0.12, usure + 0.02 * sin(TIME * 0.6 + c.g * 60.0));
		float fente = (1.0 - smoothstep(0.02, 0.10 + 0.25 * cede, c.r)) * smoothstep(0.0, 0.25, usure);
		vec2 pente = (q.rg - 0.5) * 2.0;
		float casse_en = smoothstep(0.1, 0.9, allume);         // il va tomber : il se fend en miettes, chacune de travers
		vec2 penche = vec2(sin(c.g * 91.0), cos(c.g * 57.0)) * max(0.55 * smoothstep(0.0, 0.4, usure), 0.42 * casse_en) + fuite * 0.35 * cede;
		penche += vec2(sin(fin.g * 83.0), cos(fin.g * 61.0)) * 0.22 * parti;
		vec3 face = normalize(vec3(pente.x * 1.7 + grain.x * 1.3 + roc.x * 0.9 + penche.x, 1.0, pente.y * 1.7 - grain.y * 1.3 - roc.y * 0.9 + penche.y));
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(tourner(tourne, face), 0.0)).xyz);
		vec3 teinte = pierre * clair * (0.76 + 0.44 * c.a) * (0.72 + 0.46 * smoothstep(0.2, 0.8, q.b));
		teinte *= (1.0 - 0.50 * c.b) * (1.0 - 0.45 * fin.b) * (0.88 + 0.24 * fin.g) * (1.0 - 0.30 * parti);
		teinte *= (1.0 - 0.72 * cede) * (1.0 - 0.85 * fente);
		// Des filets de poussière glissent vers le trou.
		float coule = texture(bruit, m * 0.16 - fuite * TIME * 0.05).r;
		teinte += pierre * 0.14 * coule * smoothstep(1.6, 0.2, d) * (1.0 - fente) * length(fuite);
		// Le secteur d'un élément : la même pierre sous un voile de givre, de sable ou de cendre. Sa
		// clarté ne change pas, donc son grain et ses fissures non plus. Le bord des trous, jamais.
		vec3 lueur = morceaux > 0 ? teinte_du_morceau : element;
		float pose = max(lueur.r, max(lueur.g, lueur.b));
		vec3 ton = lueur / max(dot(lueur, vec3(0.3, 0.5, 0.2)), 0.0001);
		ALBEDO = teinte * mix(vec3(1.0), ton, (0.35 + 0.35 * smoothstep(0.3, 0.7, q.b)) * smoothstep(0.0, 0.16, pose));
		// Le bord est ébréché : il luit là où la pierre casse, puis s'éteint sur un mètre.
		float brut = 0.14 + 0.35 * smoothstep(0.1, 0.6, c.r) + 0.35 * (1.0 - c.g);
		float casse = d + (0.5 - brut) * 0.34;
		EMISSION = couleur_vide * (0.05 * fente + 0.10 * cede * (1.0 - fente) * clair) + lueur * 0.05 * c.b
			+ couleur_bord * force_bord * luit * (smoothstep(0.20, 0.05, casse) * (0.30 + 0.90 * brut) + exp(-d * 4.5) * 0.20);
		// La braise monte dans ses fissures, pas partout, et chauffe à peine la pierre autour.
		if (allume > 0.0) {
			float chaud = casse_en * exp(-2.5 * tombe_depuis);
			float couve = smoothstep(0.42, 0.62, texture(bruit, m * 0.31 + TIME * 0.02).b);
			float large = 0.05 + 0.11 * casse_en;
			float creux = 1.0 - smoothstep(large * 0.45, large, c.r);
			float fond = 1.0 - smoothstep(0.0, large * 0.55, c.r);
			ALBEDO *= (1.0 - 0.85 * creux * casse_en) * (1.0 - 0.25 * casse_en);
			EMISSION += couleur_braise * chaud * (fond * couve + 0.16 * exp(-UV2.y * 9.0) + 0.10 * couve * exp(-c.r * 9.0));
		}
	}
}
