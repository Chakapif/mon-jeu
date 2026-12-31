shader_type spatial;
// Herbe : un tapis de touffes qui suit la vue. La place, la hauteur du sol et l'absence d'herbe
// (chemins, château, eau) se lisent dans deux images ; rien n'est stocké par touffe.
// Les marques (sol_lande.gd) la couchent sous une annonce d'attaque, ou la brûlent.
// La même lumière que le sol (diffuse_lambert, normale vers le haut) : sous un autre soleil, l'herbe et le
// sol lointain gardent la même clarté. Elle se calcule par coin : la normale est la même partout.
// Sommets écrits droit dans le monde (world_vertex_coords) : plus d'inverse de MODEL_MATRIX par coin.
// Le tapis n'est fait que de déplacements (sol_lande.gd, _tapis) : la forme d'ici est VERTEX moins sa place.
render_mode cull_disabled, diffuse_lambert, specular_disabled, shadows_disabled, vertex_lighting, world_vertex_coords;
#include "res://scripts/monde/chemins.gdshaderinc"
uniform sampler2D image : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D hauteurs : filter_linear, repeat_disable;
uniform sampler2D masque : filter_linear, repeat_disable;
uniform vec4 zone = vec4(-250.0, -250.0, 500.0, 500.0); // ce que couvre le masque : x, z, largeur, longueur (m)
// Une carte décrite par des données (scripts/monde) a une autre image à la place du masque :
// r terre et chemins, v roche, b bois et fourrés, a neige ou cendre.
uniform bool monde_de_donnees = false;
uniform sampler2D teintes : filter_linear, repeat_disable; // la couleur de chaque région, 0,5 = neutre
uniform float force_teintes = 0.0;
uniform float niveau_eau = -0.6;
uniform vec4 zone_relief = vec4(-251.25, -251.25, 502.5, 502.5); // de même pour les hauteurs, lue dans le relief
uniform vec3 oeil;
uniform float cote = 56.0;      // côté du tapis (m)
uniform float taille = 0.95;
uniform vec2 allegee = vec2(12.0, 20.0); // au-delà, une touffe n'a plus que deux rectangles sur trois, puis un (m)
uniform vec3 teinte = vec3(1.0);
uniform vec3 teinte_sol = vec3(0.1); // le pied prend la couleur de la terre
uniform float couleur = 0.4;   // ce qui reste des couleurs de l'image : 0 gris, 1 tout
// Trois plantes mêlées, par taches : la paille, le vert gris, le roux.
uniform vec3 paille = vec3(1.0);
uniform vec3 vert_gris = vec3(1.0);
uniform vec3 roux = vec3(1.0);
uniform float part_verte = 0.35;
uniform float part_rousse = 0.15;
uniform float lumiere = 1.0;
uniform float lueur = 0.0;      // part de la couleur gardée à l'ombre
const int MARQUES = 16;
uniform vec4 marques[MARQUES];  // x, z, rayon (m), force : 1 couchée, -1 brûlée, 0 rien
uniform int nombre_marques = 0;
varying float brulee;
varying float pied;
varying float presence;
float alea(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	vec2 base = MODEL_MATRIX[3].xz;
	vec2 case_ = floor((oeil.xz - base) / cote + 0.5);
	vec2 p = base + case_ * cote;
	vec2 cle = floor(p * 4.0);
	float a = alea(cle), b = alea(cle + 7.3), c = alea(cle + 3.1), e = alea(cle + 5.7);
	float h = textureLod(hauteurs, (p - zone_relief.xy) / zone_relief.zw, 0.0).r;
	vec4 m = textureLod(masque, (p - zone.xy) / zone.zw, 0.0);
	COLOR.rgb = vec3(1.0);
	float rase = 1.0; // plus courte au bord d'un chemin, et entre ses ornières
	if (monde_de_donnees) { // ni dans l'eau, ni sur la roche, ni dans une pente raide
		float hx = textureLod(hauteurs, (p + vec2(2.0, 0.0) - zone_relief.xy) / zone_relief.zw, 0.0).r;
		float hz = textureLod(hauteurs, (p + vec2(0.0, 2.0) - zone_relief.xy) / zone_relief.zw, 0.0).r;
		float permis = step(niveau_eau + 0.25, h) * (1.0 - smoothstep(0.35, 0.6, length(vec2(hx - h, hz - h)) * 0.5));
		float d = textureLod(chemins, (p - chemins_zone.xy) / chemins_zone.zw, 0.0).r * 4.0;
		if (d < CHEMIN_LOIN) {
			float use = chemin_use(p, d);
			m.r = max(m.r * smoothstep(2.4, CHEMIN_LOIN, d), step(use, 1.05));
			rase = mix(0.45, 1.0, smoothstep(1.0, 2.6, min(use, d + 0.6)));
		}
		m = vec4(m.r, (1.0 - m.r) * (1.0 - m.g) * (1.0 - m.a) * permis, 0.0, 1.0 - m.b);
		COLOR.rgb = mix(vec3(1.0), textureLod(teintes, (p - zone.xy) / zone.zw, 0.0).rgb * 2.0, force_teintes);
	}
	float loin = length(p - oeil.xz);
	float fin = 1.0 - smoothstep(cote * 0.34, cote * 0.49, loin);
	// plus rare vers le bord du tapis : pas de ligne nette où l'herbe s'arrête ; aucune touffe perdue sur un chemin
	presence = step(0.15 + c * 0.6, m.g) * step(smoothstep(cote * 0.2, cote * 0.49, loin), alea(cle + 9.1)) * fin;
	// beaucoup de petites, quelques grandes
	float ech = taille * mix(0.55, 1.45, a * a) * presence * rase;
	float de_la_vue = distance(p, CAMERA_POSITION_WORLD.xz) * mix(0.8, 1.2, b); // jamais toutes à la même distance
	if (UV2.x > 1.5 && de_la_vue > allegee.x || UV2.x > 0.5 && de_la_vue > allegee.y) { ech = 0.0; }
	if (ech == 0.0) { // rien à dessiner : le rectangle se réduit à un point, comme avant, sans le reste du calcul
		VERTEX = vec3(p.x, h, p.y);
		NORMAL = vec3(0.0, 1.0, 0.0);
	} else {
	float tache = 0.5 + 0.5 * sin(p.x * 0.19 + 2.1 * sin(p.y * 0.11)) * sin(p.y * 0.16 + 1.8 * sin(p.x * 0.09));
	float d = alea(cle + 2.2);
	COLOR.rgb *= d < part_verte * 2.0 * tache ? vert_gris : (d > 1.0 - part_rousse * 2.0 * (1.0 - tache) ? roux : paille);
	float an = b * 6.283;
	mat2 r = mat2(vec2(cos(an), sin(an)), vec2(-sin(an), cos(an)));
	float couchee = 0.0;
	brulee = 0.0;
	for (int i = 0; i < nombre_marques; i++) {
		float dedans = 1.0 - smoothstep(marques[i].z + 0.3, marques[i].z + 0.8, distance(p, marques[i].xy));
		couchee = max(couchee, dedans * marques[i].w);
		brulee = max(brulee, dedans * -marques[i].w);
	}
	// Le rectangle s'arrête au plus haut brin de la plante : le vide au-dessus coûtait sans se voir.
	float plante = floor(e * 3.999);
	float vide = plante < 0.5 ? 0.17 : (plante < 1.5 ? 0.09 : (plante < 2.5 ? 0.43 : 0.05));
	vec3 v = (VERTEX - MODEL_MATRIX[3].xyz) * vec3(1.0, 1.0 - 0.9 * couchee - 0.6 * brulee, 1.0) * (UV.y < 0.5 ? vec3(1.0, 1.0 - vide, 1.0) : vec3(1.0));
	UV.y = max(UV.y, vide);
	v.xz = r * v.xz;
	v *= ech;
	pied = UV.y;
	float vague = sin(TIME * 1.3 + p.x * 0.35 + p.y * 0.21) * 0.5 + sin(TIME * 2.7 + p.x) * 0.2;
	v.xz += vec2(0.10, 0.06) * vague * (1.0 - UV.y) * ech;
	// chaque coin suit le sol sous lui : dans une pente, aucun pied en l'air
	h = textureLod(hauteurs, (p + v.xz - zone_relief.xy) / zone_relief.zw, 0.0).r;
	vec3 w = vec3(p.x, h - 0.02 - 0.085 * ech, p.y) + v;
	VERTEX = w;
	NORMAL = vec3(0.0, 1.0, 0.0); // comme le sol
	UV.x = (plante + UV.x) * 0.25;
	COLOR.rgb *= mix(0.75, 1.2, m.a) * mix(0.85, 1.15, b);
	}
}
void fragment() {
	// Les brins partent de hauteurs différentes et se séparent vers le pied : jamais de barre posée sur le sol.
	// Ce test-là d'abord : sous le pied d'un brin, l'image n'est pas lue.
	float brin = alea(vec2(floor(UV.x * 260.0), 3.0));
	if (pied > 0.72 + 0.28 * brin) { discard; }
	vec4 c = texture(image, UV, -1.0); // un peu plus net que ce que Godot choisirait
	if (c.a < 0.46 + 0.35 * smoothstep(0.60, 0.95, pied)) { discard; }
	float g = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	vec3 v = mix(vec3(g), c.rgb, couleur) * teinte * COLOR.rgb * lumiere * mix(0.45, 1.15, smoothstep(0.03, 0.30, g));
	v /= 1.0 + 1.5 * dot(v, vec3(0.3, 0.59, 0.11)); // retient les brins clairs, sans les aplatir
	v = mix(v, teinte_sol, smoothstep(0.45, 0.95, pied) * 0.7);
	ALBEDO = v * (1.0 - 0.9 * brulee);
	EMISSION = ALBEDO * lueur;
	ROUGHNESS = 1.0;
}
