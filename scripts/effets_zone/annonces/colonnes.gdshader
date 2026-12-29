// Des colonnes de sable, de poussière ou de vapeur qui montent du sol, de plus en plus haut ;
// au coup elles jaillissent, puis retombent. Une par instance, posée au sol, tournée vers la
// caméra sans jamais se coucher. INSTANCE_CUSTOM : tirage, distance à celui qui frappe (0 à
// 1), deux tirages.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "annonce.gdshaderinc"

uniform vec3 teinte : source_color = vec3(0.6, 0.5, 0.35);
uniform float hauteur_m = 1.6;   // les plus hautes, juste avant le coup
uniform float large_m = 0.7;
uniform float opacite = 0.6;
uniform float tourbillon = 0.3;  // de 0, un jet droit, à 1, une trombe

varying vec2 lu;     // en travers de -1 à 1, et hauteur de 0 à 1
varying float force;
varying float sort;

void vertex() {
	vec4 t = INSTANCE_CUSTOM;
	float w = travail_a(t.y);
	float jaillit = age >= 0.0 ? 1.0 + 0.9 * smoothstep(0.0, 0.12, age) : 1.0;
	force = dans_la_limite(MODEL_MATRIX[3].xyz) * smoothstep(0.35 * t.x, 0.35 * t.x + 0.3, w) * step(mix(depart_m, portee, t.y), bout_m);
	sort = t.z;
	vec3 haut = normalize(MODEL_MATRIX[1].xyz);
	vec3 droite = normalize(cross(haut, INV_VIEW_MATRIX[2].xyz) + vec3(0.0001));
	lu = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float h = hauteur_m * mix(0.45, 1.0, t.w) * mix(0.25, 1.0, w) * jaillit * force;
	float large = large_m * mix(0.7, 1.2, t.z) * (0.45 + 0.75 * lu.y);
	float balance = tourbillon * 0.25 * sin(TIME * 5.0 + lu.y * 4.0 + t.x * 40.0) * lu.y;
	vec3 ici = MODEL_MATRIX[3].xyz + haut * lu.y * h + droite * (lu.x * large * 0.5 + balance);
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = ici;
}

void fragment() {
	// Une colonne ronde : les stries courent autour, plus serrées sur les côtés.
	float rond = asin(clamp(lu.x, -0.99, 0.99)) / 3.14159;
	float n = texture(bruit, vec2(rond * 0.35 + sort + TIME * tourbillon * 0.3 + lu.y * tourbillon * 0.4, lu.y * 0.25 - TIME * 0.5)).r;
	float fin = texture(bruit, vec2(rond * 1.1 + sort, lu.y * 0.5 - TIME * 1.0)).b;
	float corps = sqrt(max(1.0 - lu.x * lu.x, 0.0));
	float mange = smoothstep(0.1, 0.75, corps - lu.y * lu.y * 0.7 + (n - 0.5) * 0.55);
	float a = mange * opacite * force * smoothstep(0.0, 0.08, lu.y) * (0.75 + 0.25 * fin);
	ALBEDO = teinte * (0.8 + 0.3 * lu.x + 0.4 * n) * a;
	ALPHA = a;
}
