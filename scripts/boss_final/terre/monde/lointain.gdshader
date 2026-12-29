// Ce qui se dresse à l'horizon : buttes et ruines, vues à travers la poussière. La brume de
// Godot n'a qu'une couleur, la même du sol au ciel : une butte y devient une feuille de
// papier. Ici, plus la pierre est loin, plus elle prend la couleur du ciel qui est derrière.
shader_type spatial;
render_mode specular_disabled, shadows_disabled;

uniform sampler2D couleur : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(0.5);
uniform float carreau_m = 18.0;     // 0 : la pierre garde ses propres coordonnées
uniform float force_relief = 1.0;
uniform float bancs = 0.0;          // les couches claires et sombres du grès
uniform float portee_m = 260.0;     // à cette distance, la poussière en a mangé les deux tiers
uniform float pied_m = 9.0;         // elle est plus épaisse au ras du sol
// Comme dans ciel.gdshader.
uniform vec3 haut : source_color = vec3(0.2, 0.2, 0.22);
uniform vec3 horizon : source_color = vec3(0.5, 0.45, 0.38);
uniform vec3 nuage : source_color = vec3(0.3, 0.27, 0.23);
uniform vec3 astre : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 vers_astre = vec3(0.0, 0.2, 1.0);
uniform float halo = 0.6;
uniform float couvert = 0.7;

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
	if (carreau_m > 0.0) {
		vec3 p = ici / carreau_m;
		vec3 poids = pow(abs(normalize(pan)), vec3(5.0));
		poids /= poids.x + poids.y + poids.z;
		pierre = texture(couleur, p.zy).rgb * poids.x + texture(couleur, p.xz).rgb * poids.y + texture(couleur, p.xy).rgb * poids.z;
		vec2 nx = texture(relief, p.zy).xy * 2.0 - 1.0;
		vec2 ny = texture(relief, p.xz).xy * 2.0 - 1.0;
		vec2 nz = texture(relief, p.xy).xy * 2.0 - 1.0;
		vec3 n = normalize(pan) + force_relief * (vec3(0.0, nx.y, nx.x) * poids.x + vec3(ny.x, 0.0, ny.y) * poids.y + vec3(nz.xy, 0.0) * poids.z);
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	} else {
		pierre = texture(couleur, UV).rgb;
		NORMAL_MAP = texture(relief, UV).xyz;
		NORMAL_MAP_DEPTH = force_relief;
	}
	float couche = texture(bruit, vec2(ici.x * 0.0012 + ici.z * 0.0009, ici.y * 0.031)).g;
	float coulure = texture(bruit, vec2((ici.x + ici.z) * 0.035, ici.y * 0.006)).b;
	pierre *= mix(1.0, 0.45 + 1.1 * smoothstep(0.35, 0.65, couche), bancs) * mix(1.0, 0.7 + 0.6 * coulure, bancs);
	ALBEDO = pierre * teinte;
	ROUGHNESS = 1.0;

	vec3 d = normalize(monde - CAMERA_POSITION_WORLD);
	float h = max(d.y, 0.0);
	float s = max(dot(d, vers_astre), 0.0);
	vec3 ciel = mix(horizon, haut, pow(smoothstep(0.0, 0.75, h), 0.65));
	ciel = mix(ciel, nuage + astre * pow(s, 3.0) * 0.28 * halo, 1.1 * couvert * smoothstep(0.0, 0.14, h));
	ciel += astre * (0.30 * pow(s, 5.0) + 0.55 * pow(s, 40.0)) * halo * 0.8;
	ciel *= mix(0.80, 0.92, s);  // jamais plus clair que le ciel derrière elle
	float loin = 1.0 - exp(-length(VERTEX) / portee_m);
	float ras = exp(-max(monde.y, 0.0) / pied_m) * smoothstep(60.0, 180.0, length(VERTEX));
	FOG = vec4(ciel, clamp(loin + (1.0 - loin) * 0.7 * ras, 0.0, 0.94));
}
