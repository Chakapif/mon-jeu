// Du sable qui gicle, penche et retombe en grains (le Ver) ; la fumée filmée est dans
// colonnes.gdshader. Des colonnes qui montent du sol, de plus en plus haut ;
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
uniform float gerbe = 0.0;       // de 0, une colonne, à 1, du sable qui gicle, penche et retombe en grains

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
	float large = large_m * mix(0.8, 1.4, t.z);
	float balance = tourbillon * 0.25 * sin(TIME * 5.0 + lu.y * 4.0 + t.x * 40.0) * lu.y;
	balance += gerbe * (t.w - 0.5) * 1.6 * lu.y * lu.y * h;
	vec3 ici = MODEL_MATRIX[3].xyz + haut * lu.y * h + droite * (lu.x * large * 0.5 + balance);
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = ici;
}

void fragment() {
	// Une colonne ronde : les stries courent autour, plus serrées sur les côtés.
	// Large au pied, étranglée, puis elle s'évase en se défaisant ; ses bords ondulent.
	float bord = textureLod(bruit, vec2(sort + sign(lu.x) * 0.3, lu.y * 0.45 - TIME * 0.35), 1.0).r;
	float profil = 0.7 + 0.2 * lu.y - 0.3 * sin(3.14159 * min(lu.y * 1.3, 1.0));
	float x = lu.x / (mix(profil, 0.3 + 0.65 * sqrt(lu.y), gerbe) + 0.35 * (bord - 0.4));
	float rond = asin(clamp(x, -0.99, 0.99)) / 3.14159;
	float n = texture(bruit, vec2(rond * 0.35 + sort + TIME * tourbillon * 0.3 + lu.y * tourbillon * 0.4, lu.y * 0.25 - TIME * 0.5)).r;
	float fin = texture(bruit, vec2(rond * 1.1 + sort, lu.y * 0.5 - TIME * 1.0)).b;
	float corps = max(1.0 - x * x, 0.0);
	float mange = smoothstep(0.1, 0.75, corps - lu.y * lu.y * 0.7 + (n - 0.5) * 0.55) * smoothstep(0.0, 0.25, corps);
	// En gerbe, il se défait en grains à mesure qu'il monte.
	float grains = texture(bruit, vec2(lu.x * 1.3 + sort * 3.0, lu.y * 1.1 - TIME * 0.9)).b;
	mange *= mix(1.0, smoothstep(0.55, 0.68, grains + 0.35 * (1.0 - lu.y)), gerbe * smoothstep(0.05, 0.6, lu.y));
	float a = mange * opacite * force * smoothstep(0.0, 0.08, lu.y) * (0.75 + 0.25 * fin);
	ALBEDO = teinte * (0.8 + 0.3 * x + 0.4 * n) * a;
	ALPHA = a;
}
