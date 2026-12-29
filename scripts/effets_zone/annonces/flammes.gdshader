// Parer : des langues de lumière montent du bord de la zone, comme des cierges. Des carrés
// debout sur le contour (sol_brise.gd, rideaux()). UV.y : hauteur, de 0 à 1 ; UV2.x : place
// le long du contour.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "annonce.gdshaderinc"

uniform vec3 lisere : source_color = vec3(1.0, 0.7, 0.2);
uniform vec3 lisere_vif : source_color = vec3(1.0, 0.95, 0.8);
uniform float flammes_m = 0.6;

varying vec2 lu;     // le long du bord, et hauteur de 0 à 1
varying vec2 place;
varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place = VERTEX.xz;
	lu = vec2(UV2.x, UV.y);
	VERTEX.y += sol_a(place) + UV.y * flammes_m;
}

void fragment() {
	if (avant_la_limite(monde) < 0.0) {
		discard;
	}
	float dedans;
	float le_long;
	mesurer_ou(place, vec2(0.0, lu.x), dedans, le_long);
	float la = smoothstep(0.0, 0.06, part) * tient();
	// Chaque langue a sa hauteur, change lentement, et se penche un peu en montant.
	float penche = lu.y * 0.18 * sin(TIME * 2.3 + lu.x * 0.9);
	float haute = textureLod(bruit, vec2((lu.x + penche) * 0.42, TIME * 0.11), 0.0).b;
	float grande = textureLod(bruit, vec2((lu.x + penche) * 0.09 + 0.5, TIME * 0.07), 0.0).r;
	float cime = (0.12 + 0.88 * smoothstep(0.3, 0.85, haute) * smoothstep(0.2, 0.7, grande)) * (0.55 + 0.45 * part);
	float leche = textureLod(bruit, vec2(lu.x * 0.8, lu.y * 0.35 - TIME * 0.5), 0.0).b;
	float h = lu.y / max(cime, 0.05);
	// Deux zones qui se croisent : rien entre elles.
	float corps = (1.0 - smoothstep(0.35, 1.0, h + 0.45 * (leche - 0.5))) * la * step(dedans, 0.06);
	// Presque blanc au pied, doré dans le corps, et la pointe se perd dans l'air.
	vec3 teinte = mix(lisere_vif, lisere, smoothstep(0.05, 0.5, h));
	float pied = exp(-lu.y * flammes_m * 9.0) * la * step(dedans, 0.06);
	ALBEDO = teinte * corps * (0.55 + 0.45 * leche) + lisere * pied * 0.35;
	// Assez couvrant pour rester doré sur un sol clair.
	ALPHA = clamp(corps * 0.7, 0.0, 1.0);
}
