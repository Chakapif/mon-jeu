// Même maillage que sol_brise.gdshader : au coup, ce sont ces morceaux-là qui s'envolent.
// CUSTOM0 : milieu du morceau, tirage. UV.y : 1 sur les côtés. COLOR : la couleur du sol.
#include "annonce.gdshaderinc"
#include "sol_vu.gdshaderinc"

uniform float leve_m = 0.25;   // de combien les plus hauts se lèvent
uniform float penche = 0.35;   // de combien ils basculent, en radians
uniform float tremble = 0.0;
uniform float effrite = 0.0;   // de 0 à 1 : des morceaux de toutes les tailles, le reste part en poudre
uniform float tranche_claire = 0.0;  // de 0 à 1 : la même matière dans la masse, comme la neige
uniform vec3 depot : source_color = vec3(0.1);  // sa croûte, s'il fige
uniform vec4 flanc : source_color = vec4(0.0);  // la terre sous l'herbe ; transparente, un flanc comme le dessus

varying vec3 repos;
varying float jour;
varying float sous;   // mètres sous le dessus de la dalle

void vertex() {
	vec3 centre = CUSTOM0.xyz;
	float a = CUSTOM0.w;
	float b = fract(a * 13.7);
	float c = fract(a * 29.3);
	float libre = lache(centre.xz, a);
	if (garde_bord_m > 0.0 && !par_morceaux) {
		float dedans;
		float le_long;
		mesurer(centre.xz, dedans, le_long);
		libre *= loin_du_bord(dedans);
	}
	float ici = sol_a(VERTEX.xz);
	repos = vec3(VERTEX.x, ici, VERTEX.z);
	sous = -VERTEX.y;
	vec3 axe = normalize(vec3(b - 0.5, 0.0, c - 0.5) + vec3(0.001, 0.0, 0.0));
	float secousse = sin(TIME * mix(28.0, 47.0, b) + a * 60.0) * tremble * part;
	float angle = libre * penche * mix(0.25, 1.0, c) + secousse * 0.05;
	float co = cos(angle);
	float si = sin(angle);
	vec3 v = (VERTEX - centre) * mix(0.96, 0.45 + 0.5 * c, effrite) * dans_la_limite((MODEL_MATRIX * vec4(centre, 1.0)).xyz);
	v = v * co + cross(axe, v) * si + axe * dot(axe, v) * (1.0 - co);
	VERTEX = centre + v;
	// Endormi, il reste caché dans la dalle.
	VERTEX.y += mix(-0.4, leve_m * mix(0.25, 1.0, b * b) * libre + 0.02, step(0.01, libre)) + secousse * 0.03 + ici;
	vec3 n = NORMAL * co + cross(axe, NORMAL) * si;
	jour = clamp(dot(n, vec3(0.42, 0.84, 0.35)) / 0.84, 0.12, 1.7);
}

// Sous l'herbe, la terre : des couches plus ou moins sombres, des racines près du dessus et
// quelques cailloux. Elle prend la lumière du sol autour, « vu » contre sa couleur de jour.
// le_long : place sur le tour du morceau ; bas : mètres sous l'herbe.
vec3 terre_du_flanc(vec3 vu, vec3 au_jour, float le_long, float bas) {
	const vec3 OEIL = vec3(0.21, 0.72, 0.07);
	float lumiere = clamp(dot(vu, OEIL) / max(dot(au_jour, OEIL), 0.02), 0.04, 1.4);
	float couche = texture(bruit, vec2(le_long * 0.35, bas * 2.6)).r;
	float grain = texture(bruit, vec2(le_long, bas) * 2.9 + 0.37).r;
	vec3 terre = flanc.rgb * mix(0.55, 1.35, couche) * mix(0.75, 1.2, grain);
	float caillou = smoothstep(0.66, 0.72, texture(bruit, vec2(le_long, bas * 1.3) * 1.7 + 0.71).r);
	terre = mix(terre, vec3(dot(flanc.rgb, vec3(0.6))) * mix(1.1, 1.9, grain), caillou * 0.8);
	float racine = smoothstep(0.7, 0.76, texture(bruit, vec2(le_long * 6.0, bas * 0.8)).r) * (1.0 - smoothstep(0.05, 0.22, bas));
	terre = mix(terre, flanc.rgb * 2.1, racine * 0.6);
	return terre * lumiere;
}


void fragment() {
	float cassure = texture(bruit, repos.xz * 0.9 + UV.yy * 0.3).r;
	vec3 vu = sol_vu(a_l_ecran(repos, PROJECTION_MATRIX * VIEW_MATRIX * MODEL_MATRIX), COLOR.rgb);
	if (fige > 0.0) {
		vu = mix(vu, basalte(repos.xz, depot), fige);
	}
	vec3 dessus = vu * mix(pow(jour, 1.4), 0.6 + 0.4 * jour, tranche_claire);
	vec3 tranche = max(vu, COLOR.rgb * 0.5 * (1.0 - fige)) * (0.25 + 0.5 * cassure) * (0.5 + 0.5 * jour);
	// Dans la masse, la neige est aussi blanche que dessus : à peine plus bleue à l'ombre.
	tranche = mix(tranche, vu * vec3(0.90, 0.96, 1.04) * (0.72 + 0.3 * cassure) * (0.72 + 0.28 * min(jour, 1.0)), tranche_claire);
	vec3 pierre_ici = mix(dessus, tranche, UV.y);
	if (flanc.a > 0.0) {
		vec3 terre = terre_du_flanc(vu, COLOR.rgb, repos.x + repos.z, sous) * (0.6 + 0.4 * jour);
		// L'herbe déborde un peu sur la tranche.
		pierre_ici = mix(pierre_ici, terre, UV.y * smoothstep(0.0, 0.045, sous + (cassure - 0.5) * 0.04));
	}
	// L'arête prend la lumière : une cassure fraîche.
	float arete = (1.0 - smoothstep(0.0, 0.035, UV.x)) * (1.0 - UV.y);
	// La lumière du boss monte d'en dessous : elle lèche les côtés et mord sur l'arête.
	vec3 dessous = eclaire(repos.xz) * (mix(autour, lueur, 0.25) * UV.y * (0.5 + 1.2 * smoothstep(0.0, 0.5, sous)) * (0.5 + cassure)
		+ lueur * arete * 0.6 + autour * (1.0 - UV.y) * 0.7 * exp(-UV.x * 7.0));
	ALBEDO = pierre_ici * (1.0 + 0.7 * arete * cassure) * (1.0 - 0.45 * rayonne) + dessous;
	ALPHA = 1.0;
}
