shader_type spatial;
// Une vieille neige qui tient par plaques (scripts/lieux/decor/decor_de_lieu.gd).
// Sur un modèle : sur ce qui regarde le ciel. Au sol, « rayon » : pleine au milieu, elle se défait vers le bord.
// Ce qui n'est pas couvert n'est pas dessiné : aucune transparence à trier.
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float quantite : hint_range(0.0, 1.0) = 0.6;
uniform float rayon = 0.0;   // m ; 0 : sur un modèle
uniform vec3 creux : source_color = vec3(0.55, 0.60, 0.68);
uniform vec3 bosse : source_color = vec3(0.82, 0.85, 0.89);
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
	float tas = gros * 0.62 + fin * 0.38;
	float part = rayon > 0.0 ? mix(1.0, 0.12, smoothstep(0.35, 1.0, bord)) * mix(0.62, 1.05, quantite)
			: smoothstep(0.35, 0.8, haut.y) * mix(0.35, 0.95, quantite);
	if (tas > part || bord > 1.0) { discard; }
	float pas = 0.35;
	vec2 pente = vec2(texture(bruit, (monde.xz + vec2(pas, 0.0)) * 0.37).r, texture(bruit, (monde.xz + vec2(0.0, pas)) * 0.37).r) - texture(bruit, monde.xz * 0.37).r;
	vec3 n = normalize(normalize(haut) + vec3(-pente.x, 0.0, -pente.y) * 1.6);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = mix(creux, bosse, smoothstep(0.0, 0.35, part - tas) * 0.7 + fin * 0.3);
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;
}
