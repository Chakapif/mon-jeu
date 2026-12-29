// Les gravats posés sur la zone : ils tressautent de plus en plus fort, glissent en spirale
// vers le milieu, ou filent tout droit vers celui qui frappe. Un par instance, posé au sol (tous au même endroit s'ils
// glissent). INSTANCE_CUSTOM : tirage, distance à celui qui frappe (0 à 1), deux tirages.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled, shadows_disabled, fog_disabled;
#include "annonce.gdshaderinc"

uniform vec3 pierre : source_color = vec3(0.3, 0.29, 0.36);
uniform float taille_m = 0.12;
uniform float saute_m = 0.1;
uniform bool glisse = false;
uniform float aspire = 0.0;

void vertex() {
	vec4 t = INSTANCE_CUSTOM;
	float w = travail_a(glisse ? 0.0 : t.y);
	float grand = taille_m * mix(0.3, 1.0, t.w * t.w) * smoothstep(t.x * 0.5, t.x * 0.5 + 0.06, w) * dans_la_limite(MODEL_MATRIX[3].xyz);
	float a = fract(t.x * 23.7) * TAU;
	vec3 ici = vec3(0.0);
	if (glisse) {
		float u = fract(t.x + TIME * 0.3 * mix(0.8, 1.2, t.w));
		float r = portee * mix(0.35, 0.96, sqrt(t.z)) * pow(1.0 - u, 1.3);
		a += 2.4 * u + 2.0 * u * u * u;
		ici = vec3(origine.x + cos(a) * r, 0.0, origine.y + sin(a) * r);
		ici.y = sol_a(ici.xz);
		grand *= smoothstep(0.0, 0.1, u) * (1.0 - smoothstep(0.85, 1.0, u));
		a *= 3.0;
	} else if (aspire > 0.0) {
		// Le long de Z : il part de sa place et roule jusqu'à lui.
		float u = fract(t.x + TIME * mix(0.35, 0.8, t.w));
		ici.z = -mix(depart_m, portee, t.y) * min(u * u * 1.4, 1.0) * 0.6;
		ici.y = saute_m * abs(sin(u * 19.0 + t.x * 40.0)) * w;
		grand *= smoothstep(0.0, 0.1, u) * (1.0 - smoothstep(0.8, 1.0, u));
		a += u * 14.0;
	} else {
		float bond = abs(sin(TIME * mix(9.0, 17.0, t.z) + t.x * 40.0));
		ici.y = saute_m * w * w * bond * mix(0.2, 1.0, t.z);
		a += floor(TIME * 9.0 + t.x * 9.0) * w * 0.4;
	}
	float c = cos(a);
	float s = sin(a);
	vec3 v = VERTEX * vec3(1.0, 0.6, 0.8) * grand;
	VERTEX = ici + vec3(v.x * c - v.z * s, v.y + grand * 0.2, v.x * s + v.z * c);
}

void fragment() {
	vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(face, VIEW) < 0.0 ? -face : face;
	ALBEDO = pierre * 1.1;
	ROUGHNESS = 1.0;
}
