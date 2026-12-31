shader_type spatial;
// Une vieille neige qui tient par plaques (scripts/lieux/decor/decor_de_lieu.gd).
// Sur un modèle : sur ce qui regarde le ciel. Au sol, « rayon » : pleine au milieu, elle se défait vers le bord
// et il n'en reste rien avant lui. Le bord des plaques se fond par une transparence hachée (ALPHA_HASH_SCALE) :
// rien à trier. Là où elle est mince, elle est plus sale ; ailleurs, des rides de vent et un grain fin, sans
// jamais blanchir d'un coup en plein jour.
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float quantite : hint_range(0.0, 1.0) = 0.6;
uniform float rayon = 0.0;   // m ; 0 : sur un modèle
uniform vec3 creux : source_color = vec3(0.50, 0.55, 0.62);
uniform vec3 bosse : source_color = vec3(0.72, 0.75, 0.79);
uniform vec3 sale : source_color = vec3(0.40, 0.39, 0.37);   // une neige mince, mêlée de terre
uniform float fondu : hint_range(0.01, 0.5) = 0.14;           // la largeur du bord fondu d'une plaque
varying vec3 monde;
varying vec3 haut;
varying float bord;   // 0 au milieu du lieu, 1 au bout du tapis
void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	haut = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	bord = rayon > 0.0 ? length(VERTEX.xz) / rayon : 0.0;
	if (rayon <= 0.0) { VERTEX += NORMAL * 0.025 / max(length(MODEL_MATRIX[0].xyz), 0.001); }
}
void fragment() {
	float gros = texture(bruit, monde.xz * 0.043).r;
	float fin = texture(bruit, monde.xz * 0.37 + monde.y * vec2(0.21, 0.13)).r;
	// Vers le bord du tapis, les plaques se cassent en plus petites.
	float miettes = texture(bruit, monde.xz * 0.16 + vec2(3.7, 1.9)).r;
	float tas = mix(gros * 0.62 + fin * 0.38, miettes * 0.55 + fin * 0.45, smoothstep(0.4, 0.9, bord));
	float part = rayon > 0.0 ? mix(1.0, 0.0, smoothstep(0.3, 0.95, bord)) * mix(0.62, 1.05, quantite)
			: smoothstep(0.35, 0.8, haut.y) * mix(0.35, 0.95, quantite);
	float epais = part - tas;   // < 0 : pas de neige ici
	if (epais < -fondu || bord > 1.0) { discard; }
	ALPHA = smoothstep(-fondu, fondu * 0.5, epais);
	ALPHA_HASH_SCALE = 1.0;
	// Le relief : rides de vent (allongées), bosses, grain.
	float pas = 0.35;
	vec2 pente = vec2(texture(bruit, (monde.xz + vec2(pas, 0.0)) * 0.37).r, texture(bruit, (monde.xz + vec2(0.0, pas)) * 0.37).r) - texture(bruit, monde.xz * 0.37).r;
	vec2 q = monde.xz * vec2(0.95, 0.24);
	float r0 = texture(bruit, q).r;
	vec2 rides = vec2(texture(bruit, q + vec2(0.06, 0.0)).r, texture(bruit, q + vec2(0.0, 0.06)).r) - r0;
	float grain = texture(bruit, monde.xz * 3.1 + vec2(0.7, 5.3)).r;
	vec3 n = normalize(normalize(haut) + vec3(-pente.x, 0.0, -pente.y) * 1.6 + vec3(-rides.x, 0.0, -rides.y) * 2.2);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 c = mix(creux, bosse, clamp(smoothstep(0.0, 0.35, epais) * 0.65 + fin * 0.25 + (r0 - 0.5) * 0.2, 0.0, 1.0));
	c *= mix(0.93, 1.03, grain);
	ALBEDO = mix(sale, c, smoothstep(0.0, 0.18, epais));
	ROUGHNESS = mix(0.86, 0.7, smoothstep(0.75, 0.95, grain));
	SPECULAR = 0.25;
}
