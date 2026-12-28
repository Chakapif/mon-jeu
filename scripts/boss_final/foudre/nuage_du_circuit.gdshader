shader_type spatial;
// Un nuage sur lequel on saute : clair dessus, sombre dessous, avec des creux. Il est
// plein, pour qu'on voie où poser les pieds, et ne dépend pas de l'éclairage : il ne
// peut pas devenir une tache blanche.
render_mode unshaded, shadows_disabled;

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec3 dessus : source_color = vec3(0.72, 0.77, 0.90);
uniform vec3 dessous : source_color = vec3(0.13, 0.14, 0.24);
uniform float creux_m = 0.28;

varying vec3 ici;
varying float pente;

void vertex() {
	ici = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	pente = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
	// Vers l'intérieur seulement : le dessus reste à la hauteur des pieds.
	VERTEX -= NORMAL * creux_m * textureLod(bruit, ici.xz * 0.045 + ici.y * 0.03, 0.0).r;
}

void fragment() {
	float gros = texture(bruit, ici.xz * 0.05 + vec2(ici.y * 0.04, TIME * 0.006)).r;
	float fin = texture(bruit, ici.xz * 0.16 - vec2(TIME * 0.008, ici.y * 0.1)).r;
	float matiere = gros * 0.6 + fin * 0.4;
	float jour = smoothstep(-0.5, 1.0, pente + (matiere - 0.5) * 1.5);
	ALBEDO = mix(dessous, dessus, jour) * mix(0.6, 1.05, matiere);
}
