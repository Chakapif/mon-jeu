// Le chemin de ce qui est aspiré : une spirale vers le cœur, de plus en plus vite.
// INSTANCE_CUSTOM : départ dans le cycle, angle, distance (0 à 1), tirage.
uniform float part = 0.0;
uniform float aspiration_m = 14.0;
uniform float hauteur = 1.4;
uniform float cycle_s = 1.5;

float avance(vec4 sort) {
	return fract(sort.x + TIME / cycle_s * mix(0.8, 1.2, sort.w));
}

vec3 chemin(float u, vec4 sort) {
	float r = aspiration_m * mix(0.25, 1.0, sqrt(sort.z)) * pow(1.0 - u, 1.4);
	float angle = sort.y * TAU + 2.6 * u + 2.2 * u * u * u;
	float y = mix(mix(0.06, 0.5, sort.w * sort.w), hauteur, u * u * u);
	return vec3(cos(angle) * r, y, sin(angle) * r);
}
