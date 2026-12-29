// Un éclat de roche qui tourne sur lui-même en volant : chacun sur son axe à lui. Pour un
// CPUParticles3D, dont l'angle (INSTANCE_CUSTOM.x) ne fait tourner que les images plates.
shader_type spatial;
render_mode cull_back, specular_disabled, shadows_disabled;

uniform vec3 roche : source_color = vec3(0.23, 0.22, 0.24);

varying float clair;

vec3 tourner(vec3 v, vec3 axe, float angle) {
	return v * cos(angle) + cross(axe, v) * sin(angle) + axe * dot(axe, v) * (1.0 - cos(angle));
}

void vertex() {
	float a = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	float b = fract(a * 57.31);
	float c = fract(a * 311.7);
	vec3 axe = normalize(vec3(a, b, c) - 0.5 + vec3(0.001));
	// Aucun n'est aussi large que haut.
	vec3 forme = VERTEX * vec3(mix(0.6, 1.3, b), mix(0.5, 1.0, c), 1.0);
	VERTEX = tourner(forme, axe, INSTANCE_CUSTOM.x);
	NORMAL = tourner(NORMAL, axe, INSTANCE_CUSTOM.x);
	clair = mix(0.7, 1.3, c);
}

void fragment() {
	ALBEDO = roche * clair;
	ROUGHNESS = 1.0;
}
