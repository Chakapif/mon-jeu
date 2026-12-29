shader_type spatial;
// La fissure d'un filon, posée par-dessus la roche (material_overlay) : une ligne brisée
// allumée d'un coup à l'autre, et la lueur qu'il faut frapper. Places dans le monde.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

const int MAX = 6;

uniform vec3 coups[MAX];
uniform int nombre = 0;
uniform vec3 pointe;
uniform float lueur = 0.0;       // 0 : pas de pointe
uniform float serre = 0.12;      // rayon de la pointe, en mètres
uniform float ouverture = 0.0;   // 0 : un trait fin, 1 : la roche va éclater
uniform vec3 couleur : source_color = vec3(0.45, 0.8, 0.95);

varying vec3 place;

float hasard(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float bruit(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hasard(i), hasard(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hasard(i + vec3(0.0, 1.0, 0.0)), hasard(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			mix(mix(hasard(i + vec3(0.0, 0.0, 1.0)), hasard(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hasard(i + vec3(0.0, 1.0, 1.0)), hasard(i + vec3(1.0)), f.x), f.y), f.z);
}

float au_trait(vec3 p, vec3 a, vec3 b) {
	vec3 ab = b - a;
	float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 0.0001), 0.0, 1.0);
	return length(p - a - ab * t);
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Le trait zigzague : la place est secouée, à deux échelles.
	vec3 tordue = place + (vec3(bruit(place * 5.0), bruit(place * 5.0 + 9.7), bruit(place * 5.0 + 23.1)) - 0.5) * 0.22
			+ (vec3(bruit(place * 17.0), bruit(place * 17.0 + 5.3), bruit(place * 17.0 + 11.9)) - 0.5) * 0.07;
	float loin = 9.0;
	for (int i = 0; i < nombre; i++) {
		loin = min(loin, au_trait(tordue, coups[i], coups[max(i - 1, 0)]));
	}
	float large = 0.012 + 0.05 * ouverture;
	float trait = 1.0 - smoothstep(large * 0.4, large, loin);
	float halo = exp(-loin * (16.0 - 9.0 * ouverture)) * (0.22 + 0.5 * ouverture);
	// La pointe : un cœur vif, et des veines autour, jamais un rond net.
	float ecart = length(place - pointe);
	float veines = pow(1.0 - abs(bruit(place * 11.0) * 2.0 - 1.0), 5.0);
	float coeur = exp(-pow(ecart / serre, 2.0) * 1.6);
	float autour = exp(-ecart / (serre * 1.7)) * (0.18 + veines);
	float bat = 0.8 + 0.2 * sin(TIME * 7.0);
	vec3 clair = mix(couleur, vec3(1.0, 0.97, 0.88), 0.65);
	ALBEDO = clair * trait * (1.6 + 1.5 * ouverture) + couleur * halo
			+ (clair * coeur * 1.5 + couleur * autour) * lueur * bat;
	ALPHA = 1.0;
}
