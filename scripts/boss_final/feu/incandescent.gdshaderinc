// La couleur de la roche fondue selon sa chaleur : 0, une croûte froide ; 1, blanche.
vec3 incandescent(float chaud) {
	vec3 feu = vec3(0.22, 0.008, 0.0) * smoothstep(0.02, 0.35, chaud);
	feu = mix(feu, vec3(0.62, 0.105, 0.008), smoothstep(0.28, 0.58, chaud));
	feu = mix(feu, vec3(1.0, 0.36, 0.045), smoothstep(0.54, 0.80, chaud));
	return mix(feu, vec3(1.25, 0.80, 0.34), smoothstep(0.86, 1.0, chaud));
}
