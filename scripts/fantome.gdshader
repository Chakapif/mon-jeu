shader_type spatial;
// Le corps d'un fantôme : ses vraies matières, pâlies et froides, à demi transparentes.
// Le bord du corps retient la lumière, le bas se perd dans la brume, et il se défait en
// lambeaux quand « presence » tombe à 0. Ni violet ni noir : ils sont au boss final.
render_mode blend_mix, depth_draw_always, cull_back, specular_disabled, shadows_disabled;

uniform sampler2D image : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(1.0);
uniform vec3 brume : source_color = vec3(0.73, 0.80, 0.85);
uniform float decolore : hint_range(0.0, 1.0) = 0.7;
uniform float opacite : hint_range(0.0, 1.0) = 0.5;
uniform float presence : hint_range(0.0, 1.0) = 1.0;
uniform float fondu_bas = 0.0;  // m au-dessus du sol ; 0 : net jusqu'en bas (une arme)

varying vec3 monde;
varying float haut;

float hasard(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float bruit(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hasard(i), hasard(i + vec3(1, 0, 0)), f.x),
			mix(hasard(i + vec3(0, 1, 0)), hasard(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hasard(i + vec3(0, 0, 1)), hasard(i + vec3(1, 0, 1)), f.x),
			mix(hasard(i + vec3(0, 1, 1)), hasard(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	haut = monde.y - MODEL_MATRIX[3].y;
}

void fragment() {
	vec3 teinte = texture(image, UV).rgb * couleur;
	teinte = mix(teinte, vec3(dot(teinte, vec3(0.3, 0.59, 0.11))), decolore);
	float bord = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.2);
	vec3 p = monde * 3.2 - vec3(0.0, TIME * 0.55, 0.0);
	float volute = bruit(p) * 0.65 + bruit(p * 2.3) * 0.35;
	ALBEDO = mix(teinte, brume, 0.28 + 0.45 * bord);
	EMISSION = brume * (0.035 + 0.16 * bord);
	ROUGHNESS = 1.0;
	float a = mix(opacite, 0.92, bord);
	if (fondu_bas > 0.0) {
		a *= smoothstep(0.0, fondu_bas, haut + (volute - 0.5) * fondu_bas);
	}
	a *= smoothstep(0.0, 0.25, presence * 1.25 - volute);
	ALPHA = clamp(a * (0.85 + 0.3 * (volute - 0.5)), 0.0, 1.0);
}
