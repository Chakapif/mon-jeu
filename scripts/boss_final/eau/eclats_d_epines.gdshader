// Une couronne d'épines qui casse : de vrais morceaux de roche, poussés par le choc, que l'eau
// freine et fait culbuter. Ils coulent, puis s'effacent. INSTANCE_CUSTOM : élan (m/s), tirage.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 roche : source_color = vec3(0.1, 0.11, 0.125);
uniform vec3 braise : source_color = vec3(0.88, 0.38, 0.11);
uniform float age = 0.0;
uniform float vie_s = 1.1;
varying vec3 grain;
varying float chaud;
varying float nuance;

vec3 tourner(vec3 p, vec3 axe, float a) {
	return p * cos(a) + cross(axe, p) * sin(a) + axe * dot(axe, p) * (1.0 - cos(a));
}

void vertex() {
	float tirage = INSTANCE_CUSTOM.w;
	float frein = 1.0 - exp(-age * 2.6);  // l'eau l'arrête vite
	vec3 axe = normalize(vec3(fract(tirage * 7.1), fract(tirage * 13.7), fract(tirage * 23.3)) - 0.5 + vec3(0.001));
	float a = tirage * TAU + frein * mix(2.0, 7.0, fract(tirage * 5.3));
	grain = VERTEX + tirage * 9.0;
	float reste = 1.0 - smoothstep(vie_s * 0.6, vie_s, age + 0.25 * vie_s * (tirage - 0.5));
	vec3 parcouru = INSTANCE_CUSTOM.xyz * frein / 2.6 + vec3(0.0, -0.9 * age * age, 0.0);
	mat3 pose = mat3(MODEL_MATRIX);
	VERTEX = tourner(VERTEX, axe, a) * reste + inverse(pose) * parcouru;
	NORMAL = tourner(NORMAL, axe, a);
	chaud = exp(-age * 5.0);
	nuance = tirage;
}

void fragment() {
	vec4 n = texture(bruit, grain.xy * 0.6 + grain.z * 0.4);
	float fin = texture(bruit, grain.yz * 1.9).r;
	ALBEDO = roche * mix(0.6, 1.5, 0.5 * nuance + 0.5 * n.r) * (0.7 + 0.6 * fin);
	ROUGHNESS = 0.75 + 0.2 * fin;
	SPECULAR = 0.3;
	EMISSION = braise * pow(n.b, 9.0) * chaud * 1.6;  // ses fentes s'éteignent dans l'eau
}
