// Ce qui se dresse à l'horizon : buttes et ruines, vues à travers la poussière. La brume de
// Godot n'a qu'une couleur, la même du sol au ciel : une butte y devient une feuille de
// papier. Ici, plus la pierre est loin, plus elle prend la couleur du ciel qui est derrière.
// La lumière est calculée ici : avec FOG, Godot ajoute la brume une seconde fois dans la
// passe du soleil (gl_compatibility), et la butte devient plus claire que le ciel.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

uniform sampler2D couleur : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(0.5);
uniform vec3 soleil : source_color = vec3(1.0);
uniform float soleil_force = 1.0;
uniform vec3 ambiante : source_color = vec3(0.4);
uniform float ambiante_force = 0.6;
uniform float carreau_m = 18.0;     // 0 : la pierre garde ses propres coordonnées
uniform float force_relief = 1.0;
uniform float bancs = 0.0;          // les couches claires et sombres du grès
uniform float portee_m = 260.0;     // à cette distance, la poussière en a mangé les deux tiers
uniform float pied_m = 14.0;        // elle est plus épaisse au ras du sol
#include "ciel.gdshaderinc"

varying vec3 ici;    // dans le modèle, en mètres
varying vec3 pan;    // la normale du modèle
varying vec3 monde;

void vertex() {
	vec3 taille = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	ici = VERTEX * taille;
	pan = NORMAL;
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 pierre;
	vec3 n;  // la normale, dans le monde
	if (carreau_m > 0.0) {
		vec3 p = ici / carreau_m;
		vec3 poids = pow(abs(normalize(pan)), vec3(5.0));
		poids /= poids.x + poids.y + poids.z;
		pierre = texture(couleur, p.zy).rgb * poids.x + texture(couleur, p.xz).rgb * poids.y + texture(couleur, p.xy).rgb * poids.z;
		vec2 nx = texture(relief, p.zy).xy * 2.0 - 1.0;
		vec2 ny = texture(relief, p.xz).xy * 2.0 - 1.0;
		vec2 nz = texture(relief, p.xy).xy * 2.0 - 1.0;
		n = normalize(pan) + force_relief * (vec3(0.0, nx.y, nx.x) * poids.x + vec3(ny.x, 0.0, ny.y) * poids.y + vec3(nz.xy, 0.0) * poids.z);
		n = normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz);
	} else {
		pierre = texture(couleur, UV).rgb;
		vec2 creux = (texture(relief, UV).xy * 2.0 - 1.0) * vec2(1.0, -1.0) * force_relief;
		n = normalize((INV_VIEW_MATRIX * vec4(NORMAL + TANGENT * creux.x + BINORMAL * creux.y, 0.0)).xyz);
	}
	float couche = texture(bruit, vec2(ici.x * 0.0012 + ici.z * 0.0009, ici.y * 0.031)).g;
	float coulure = texture(bruit, vec2((ici.x + ici.z) * 0.035, ici.y * 0.006)).b;
	pierre *= mix(1.0, 0.45 + 1.1 * smoothstep(0.35, 0.65, couche), bancs) * mix(1.0, 0.7 + 0.6 * coulure, bancs);
	vec3 lumiere = ambiante * ambiante_force * (0.75 + 0.25 * n.y) + soleil * soleil_force * max(dot(n, vers_astre), 0.0);

	vec3 ciel = ciel_vers(normalize(monde - CAMERA_POSITION_WORLD), TIME);
	float loin = 1.0 - exp(-length(VERTEX) / portee_m);
	float ras = exp(-max(monde.y, 0.0) / pied_m) * smoothstep(60.0, 180.0, length(VERTEX));
	// Au pied, la poussière est celle du sable d'en face : claire du côté de l'astre.
	vec3 d = monde - CAMERA_POSITION_WORLD;
	vec3 bas = horizon + lueur(max(dot(normalize(vec3(d.x, 0.0, d.z)), vers_astre), 0.0));
	ALBEDO = mix(pierre * teinte * lumiere, mix(ciel, bas, ras), clamp(loin + (1.0 - loin) * 0.7 * ras, 0.0, 0.94));
}
