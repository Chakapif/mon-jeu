// Des taches irrégulières, sans image : de 0 à 1, une par mètre de [p].
float mottes_alea(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float mottes(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mottes_alea(i), mottes_alea(i + vec2(1.0, 0.0)), f.x),
		mix(mottes_alea(i + vec2(0.0, 1.0)), mottes_alea(i + vec2(1.0, 1.0)), f.x), f.y);
}

// La neige tient par plaques : là où elle ne couvre qu'à moitié, des flaques nettes de quelques
// mètres, pas un mélange de grains blancs et noirs.
float neige_par_plaques(vec2 p, float part) {
	return smoothstep(0.44, 0.58, part + (mottes(p * 0.13) - 0.5) * 0.5 + (mottes(p * 0.55) - 0.5) * 0.35
		+ (mottes(p * 2.7) - 0.5) * 0.12);
}
