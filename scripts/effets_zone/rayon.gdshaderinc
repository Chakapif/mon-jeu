// Le chemin du rayon : de la pointe de son arme au bout de la zone. Il plonge, prend toute
// son épaisseur, puis rase le sol. Presque droit : c'est un rayon, pas un éclair. Tout est
// dans le repère de la zone.
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 foyer;            // d'où il sort
uniform vec3 fin;              // le bout de la zone, au sol
uniform float grosseur = 1.6;  // son rayon, en mètres
uniform float age = 0.0;
uniform float part_s = 0.2;    // il court jusqu'au bout
uniform float tient_s = 0.5;
uniform float ferme_s = 0.3;

vec3 axe_du_rayon(float s) {
	vec3 p = mix(foyer, fin, s);
	p.y = mix(foyer.y, fin.y + grosseur * 0.8, smoothstep(0.0, 0.3, s));
	vec3 long = normalize(fin - foyer + vec3(0.0001));
	vec2 onde = textureLod(bruit, vec2(s * 0.7 - TIME * 1.3, TIME * 0.4), 2.0).rb - 0.5;
	float libre = smoothstep(0.0, 0.25, s);
	p += (vec3(long.z, 0.0, -long.x) * onde.x + vec3(0.0, 0.6, 0.0) * onde.y) * 0.25 * libre;
	return p;
}

// 0 : fermé ; 1 : à toute sa grosseur. Il s'ouvre en courant, puis se pince.
float ouverture(float s) {
	float ouvre = smoothstep(0.0, 0.05, age - s * part_s);
	float ferme = 1.0 - smoothstep(tient_s, tient_s + ferme_s, age);
	return ouvre * ferme * ferme;
}

float grosseur_en(float s) {
	return grosseur * mix(0.16, 1.0, smoothstep(0.0, 0.16, s)) * (1.0 - pow(s, 30.0)) * ouverture(s);
}

// Un point de sa peau. [param uv] : tour, long. [param large] : 1 pour le rayon lui-même.
vec3 peau_du_rayon(vec2 uv, float large, out vec3 dehors, out vec3 long) {
	vec3 ici = axe_du_rayon(uv.y);
	long = normalize(axe_du_rayon(uv.y + 0.02) - ici);
	vec3 cote = normalize(cross(vec3(0.0, 1.0, 0.0), long));
	float a = uv.x * TAU;
	dehors = cote * cos(a) + cross(long, cote) * sin(a);
	float metres = uv.y * distance(foyer, fin);
	float bosse = 1.0 + 0.03 * sin(metres * 1.9 - TIME * 42.0) + 0.02 * sin(metres * 4.3 - TIME * 71.0 + a * 2.0);
	return ici + dehors * grosseur_en(uv.y) * bosse * large;
}
