shader_type spatial;
// Un corps d'énergie pure : le bord brille, des filets de foudre courent dessus.
// L'Élémentaire porte les deux charges : la seconde a ses propres filets, qui descendent.
render_mode unshaded, cull_back, shadows_disabled;

uniform vec3 teinte : source_color = vec3(0.8, 0.9, 1.0);
uniform vec3 seconde : source_color = vec3(0.8, 0.9, 1.0);
uniform float force = 1.6;
// 1 : plein d'énergie ; 0 : vidé dans le sol.
uniform float energie : hint_range(0.0, 1.0) = 1.0;

// Tout près de la caméra, le corps s'efface en pointillé : il ne bouche plus la vue quand
// un morceau arrive dans le dos du joueur. [invisible, entier], en mètres.
uniform vec2 efface_m = vec2(2.0, 4.0);

varying vec3 monde;

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x),
		mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Un filet de foudre, fin et brillant, là où le bruit passe par une valeur donnée.
float filet(vec2 place, float vitesse) {
	float trait = abs(bruit(place + vec2(0.0, -TIME * vitesse)) + 0.5 * bruit(place * 2.3 + vec2(TIME, 0.0)) - 0.75);
	return 1.0 - smoothstep(0.0, 0.14, trait);
}

void fragment() {
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (smoothstep(efface_m.x, efface_m.y, length(VERTEX)) <= grain) {
		discard;
	}
	float bord = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.6);
	vec2 place = vec2(monde.x + monde.z, monde.y) * 1.7;
	float un = filet(place, 1.6) * energie;
	float deux = filet(place.yx + vec2(17.0, 5.0), -1.1) * energie;
	// Les deux charges se partagent le corps, et leur frontière bouge lentement.
	float part = smoothstep(0.35, 0.65, bruit(place * 0.35 + vec2(TIME * 0.25, 0.0)));
	vec3 fond = mix(teinte, seconde, part);
	ALBEDO = fond * mix(0.10, 0.35, energie)
		+ fond * force * bord * mix(0.25, 0.9, energie)
		+ teinte * force * un + seconde * force * deux;
}
