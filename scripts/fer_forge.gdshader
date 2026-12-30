shader_type spatial;
// Le fer forgé du jeu : gris-noir un peu chaud, battu au marteau, la rouille dans les creux, le métal nu
// sur les arêtes frottées. Images de la banque (assets/objets/matieres, Poly Haven, CC0), posées sans couture
// dans le repère du modèle, en mètres. Aucune coordonnée d'image à préparer.
// « couleurs » : 0, le modèle n'en a pas ; 1, celles de outils/ferronnerie/forger.py (rouge : creux ;
// vert : arêtes usées ; bleu : un ton par pièce) ; 2, une seule clarté peinte (château : acier.tres).
uniform sampler2D fer : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rouille : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D marteau : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform int couleurs = 0;
uniform vec3 teinte : source_color = vec3(0.93, 0.91, 0.87);
uniform float clarte : hint_range(0.0, 4.0) = 0.55;   // à 1, beige clair en plein jour : trop clair
uniform vec3 nu : source_color = vec3(0.38, 0.37, 0.35);         // le métal frotté
uniform float usure : hint_range(0.0, 2.0) = 0.75;
uniform float part_rouille : hint_range(0.0, 1.0) = 0.45;
uniform float coups : hint_range(0.0, 2.0) = 1.0;                  // le relief du marteau
uniform float metres = 1.1;                                        // ce que couvre l'image de fer
uniform float metres_marteau = 0.55;
uniform float neutre : hint_range(0.0, 1.0) = 0.45;                // le feu réchauffe le fer, sans le rendre brun
uniform float metal : hint_range(0.0, 1.0) = 0.28;
varying vec3 ici;
varying vec3 sens;
varying float taille;
void vertex() { ici = VERTEX; sens = NORMAL; taille = length(MODEL_MATRIX[0].xyz); }
vec3 trois(sampler2D image, vec3 p, vec3 a) { return texture(image, p.zy).rgb * a.x + texture(image, p.xz).rgb * a.y + texture(image, p.xy).rgb * a.z; }
void fragment() {
	vec3 n = normalize(sens);
	vec3 a = pow(abs(n), vec3(5.0)); a /= a.x + a.y + a.z;
	vec3 p = ici * taille;
	float creux = couleurs == 1 ? COLOR.r : 1.0;
	float arete = couleurs == 1 ? COLOR.g : 0.0;
	float ton = couleurs == 1 ? COLOR.b : 0.5;
	vec3 decale = p + ton * vec3(3.1, 7.7, 1.3);
	vec3 c = trois(fer, decale / metres, a);
	float grain = dot(c, vec3(0.33));
	vec3 r = trois(rouille, decale / (metres * 1.6), a);
	// La rouille tient dans les creux, et par plaques là où l'image en a.
	float brune = smoothstep(0.02, 0.16, r.r - r.b * 1.15);
	float prise = clamp((1.0 - creux) * 1.5 + brune * 0.55 - arete, 0.0, 1.0) * part_rouille;
	c *= teinte * clarte * mix(0.78, 1.22, ton);
	if (couleurs == 2) { c *= mix(0.6, 1.5, COLOR.r); }
	c = mix(c, r * 0.55, prise);
	float nue = clamp(arete * 1.5 * usure * smoothstep(0.02, 0.10, grain), 0.0, 1.0);
	c = mix(c, nu, nue * 0.8);
	ALBEDO = c * mix(0.22, 1.0, creux);
	vec3 m = vec3(0.0);
	vec3 q = decale / metres_marteau;
	vec2 tx = texture(marteau, q.zy).xy * 2.0 - 1.0; vec2 ty = texture(marteau, q.xz).xy * 2.0 - 1.0; vec2 tz = texture(marteau, q.xy).xy * 2.0 - 1.0;
	m = vec3(0.0, tx.y, tx.x) * a.x + vec3(ty.x, 0.0, ty.y) * a.y + vec3(tz.x, tz.y, 0.0) * a.z;
	vec3 battu = normalize(n + m * coups);
	NORMAL = normalize((VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * battu, 0.0)).xyz) * (FRONT_FACING ? 1.0 : -1.0);
	METALLIC = metal * (1.0 - prise);
	ROUGHNESS = mix(mix(0.58, 0.95, prise), 0.34, nue);
	AO = creux;
	AO_LIGHT_AFFECT = 0.35;
}
void light() {
	vec3 l = mix(LIGHT_COLOR, vec3(dot(LIGHT_COLOR, vec3(0.35, 0.5, 0.15))), neutre) * ATTENUATION;
	float face = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += l * face / PI;
	float dur = exp2(9.0 * (1.0 - ROUGHNESS));
	float eclat = pow(clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0), dur) * (dur + 8.0) * 0.04;
	SPECULAR_LIGHT += l * face * eclat * mix(0.05, 0.5, METALLIC) * SPECULAR_AMOUNT;
}
