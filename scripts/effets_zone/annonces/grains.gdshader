// Ce qui vole au-dessus de la zone : braises, neige, sable, étincelles… selon la matière.
// Un grain par instance, posé au sol. INSTANCE_CUSTOM : tirage, distance à celui qui
// frappe (0 à 1), deux tirages.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "annonce.gdshaderinc"

uniform vec3 teinte : source_color = vec3(1.0);
uniform float brille = 1.0;   // 1 : de la lumière ; 0 : une matière sombre, qui cache
uniform float monte_m = 1.5;  // jusqu'où il monte ; négatif : il tombe de là
uniform float file_m = 0.2;   // de combien il file de côté
uniform float taille_m = 0.05;
uniform float etire = 1.0;    // étiré dans le sens où il va

varying float vif;

vec3 ou(float u, vec4 tirage) {
	float a = tirage.z * TAU;
	float h = monte_m >= 0.0 ? u : u - 1.0;
	return vec3(sin(u * 5.0 + a) * 0.2 + file_m * u, h * monte_m * mix(0.4, 1.0, tirage.w), cos(u * 4.0 + a) * 0.2 + file_m * 0.35 * u);
}

void vertex() {
	vec4 t = INSTANCE_CUSTOM;
	float u = fract(t.x + TIME * mix(0.4, 0.85, fract(t.x * 17.3)));
	mat3 dalle = mat3(MODEL_MATRIX);  // la gravité se retourne : le haut suit la dalle
	vec3 ici = MODEL_MATRIX[3].xyz + dalle * ou(u, t);
	vec3 vers = (VIEW_MATRIX * vec4(dalle * (ou(u + 0.02, t) - ou(u, t)), 0.0)).xyz;
	vec2 sens = length(vers.xy) > 0.0001 ? normalize(vers.xy) : vec2(0.0, 1.0);
	vec2 coin = (UV * 2.0 - 1.0) * taille_m * mix(0.45, 1.0, t.w) * vec2(1.0, etire) * dans_la_limite(MODEL_MATRIX[3].xyz);
	vif = smoothstep(0.0, 0.1, u) * smoothstep(0.0, 0.35, 1.0 - u) * smoothstep(t.y * 0.5, t.y * 0.5 + 0.15, part) * step(mix(depart_m, portee, t.y), bout_m) * mix(1.0, 0.6 + 0.4 * sin(TIME * 9.0 + t.z * 60.0), brille) * tient();
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ici, 1.0));
	VERTEX = vec3(vec2(sens.y, -sens.x) * coin.x + sens * coin.y, 0.0);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float plein = (1.0 - smoothstep(0.35, 0.9, r)) * vif;
	float clarte = exp(-r * r * 3.5) * vif * (1.0 - smoothstep(0.8, 1.0, r));
	ALBEDO = mix(teinte * plein, mix(teinte, vec3(1.0), 0.35 * exp(-r * 3.0)) * clarte * 1.8, brille);
	ALPHA = mix(plein, clarte * 0.35, brille);
}
