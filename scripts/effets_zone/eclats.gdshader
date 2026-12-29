// Les éclats d'un coup : de vraies esquilles de roche, à arêtes vives, qui sautent du sol,
// tournent et retombent. Une instance par éclat, posée au sol ; INSTANCE_CUSTOM : retard
// (part de l'onde), deux tirages, taille en mètres.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled, shadows_disabled, fog_disabled;
#include "annonces/limite.gdshaderinc"

const int NEANT = 3;

uniform int allure = 0;
uniform vec3 pierre : source_color = vec3(0.3, 0.29, 0.36);
uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);
uniform float onde_s = 0.12;
uniform float vie_s = 1.0;
uniform float age = 0.0;

varying float ardeur;

void vertex() {
	float a = INSTANCE_CUSTOM.y;
	float b = INSTANCE_CUSTOM.z;
	float t = max(age - INSTANCE_CUSTOM.x * onde_s, 0.0);
	float k = clamp(t / (vie_s * mix(0.6, 1.0, b)), 0.0, 1.0);
	float tour = a * TAU;
	vec3 vers = vec3(cos(tour), 0.0, sin(tour));
	vec3 vole = allure == NEANT
			? vers * t * mix(0.3, 1.4, a) + vec3(0.0, t * mix(2.0, 6.5, b) - 7.0 * t * t, 0.0)  // puis aspiré par le trou
			: vers * t * mix(0.6, 3.0, b) + vec3(0.0, t * mix(3.0, 8.0, fract(a * 9.7)) - 9.0 * t * t, 0.0);
	float r = t * mix(5.0, 14.0, b) + a * 9.0;
	mat3 roule = mat3(vers, vec3(0.0, 1.0, 0.0), vec3(-vers.z, 0.0, vers.x))
			* mat3(vec3(cos(r), sin(r), 0.0), vec3(-sin(r), cos(r), 0.0), vec3(0.0, 0.0, 1.0));
	float taille = INSTANCE_CUSTOM.w * (1.0 - smoothstep(0.7, 1.0, k)) * step(0.0001, t) * dans_la_limite(MODEL_MATRIX[3].xyz);
	VERTEX = roule * (VERTEX * vec3(1.6, mix(0.35, 0.65, b), 0.8)) * taille + vole;
	NORMAL = roule * NORMAL;
	// La cassure rougeoie un instant, dessous seulement, puis ce n'est plus que de la roche.
	ardeur = clamp(0.4 - 0.7 * NORMAL.y, 0.0, 1.0) * (1.0 - smoothstep(0.0, 0.5, k));
}

void fragment() {
	ALBEDO = pierre;
	ROUGHNESS = 1.0;
	EMISSION = magie * ardeur * 0.35;
}
