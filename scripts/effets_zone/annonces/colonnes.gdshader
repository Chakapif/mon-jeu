// Des colonnes de sable, de poussière ou de vapeur qui montent du sol, de plus en plus haut ;
// au coup elles jaillissent, puis retombent. Chacune est faite de bouffées filmées qui montent
// l'une derrière l'autre : de la vraie fumée, jamais une silhouette. Une par instance, posée
// au sol, tournée vers la caméra sans se coucher. INSTANCE_CUSTOM : tirage, distance à celui
// qui frappe (0 à 1), deux tirages.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "annonce.gdshaderinc"

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 8 × 8 images
uniform vec3 teinte : source_color = vec3(0.6, 0.5, 0.35);
uniform float hauteur_m = 1.6;   // les plus hautes, juste avant le coup
uniform float large_m = 0.7;
uniform float opacite = 0.6;
uniform float tourbillon = 0.3;  // de 0, un jet droit, à 1, une trombe

const int BOUFFEES = 4;
const float TOILE = 3.0;  // largeur du carré, par mètre de colonne : elle y serpente à l'aise

varying vec2 ou;     // en mètres : en travers, et depuis le sol
varying vec2 taille; // large et haute, en mètres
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
	taille = vec2(large_m * mix(0.8, 1.4, t.z), hauteur_m * mix(0.45, 1.0, t.w) * mix(0.25, 1.0, w) * jaillit) * step(0.001, force);
	ou = vec2((UV.x - 0.5) * taille.x * TOILE, (1.0 - UV.y) * taille.y);
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = MODEL_MATRIX[3].xyz + haut * ou.y + droite * ou.x;
}

void fragment() {
	float pixel = max(length(dFdx(ou)), length(dFdy(ou)));
	float case_px = float(textureSize(planche, 0).x) / 8.0;
	vec3 vu = vec3(0.0);
	float couvre = 0.0;
	for (int i = 0; i < BOUFFEES; i++) {
		float rang = sort * 7.3 + float(i) / float(BOUFFEES) + TIME * mix(0.35, 0.5, sort);
		float u = fract(rang);  // de 0, au ras du sol, à 1, tout en haut
		float tirage = fract(sort * 13.1 + float(i) * 0.618 + floor(rang) * 0.37);
		float grosse = taille.x * mix(1.0, 2.1, pow(u, 0.7));
		vec2 milieu = vec2(taille.x * (tourbillon * 0.45 * u * sin(u * 6.0 + sort * 40.0 + TIME) + (tirage - 0.5) * 0.25), taille.y * mix(0.12, 0.8, u));
		float angle = (tirage - 0.5) * 2.2 + u * tourbillon * 2.0;
		vec2 q = (ou - milieu) / max(grosse, 0.001);
		vec2 coin = vec2(q.x * cos(angle) - q.y * sin(angle), -q.x * sin(angle) - q.y * cos(angle)) + 0.5;
		float n = floor(8.0 + u * 42.0);
		float dedans = step(abs(coin.x - 0.5), 0.49) * step(abs(coin.y - 0.5), 0.49);
		vec4 t = textureLod(planche, (coin + vec2(mod(n, 8.0), floor(n / 8.0))) / 8.0, max(log2(case_px * pixel / max(grosse, 0.001)), 0.0)) * dedans;
		float a = clamp(t.a * 1.4, 0.0, 1.0) * smoothstep(0.0, 0.12, u) * pow(1.0 - u, 0.8);
		// Le haut de chaque bouffée prend le jour.
		vec3 bouffee = teinte * (0.45 + 1.5 * t.r + 0.3 * clamp(q.y, -0.5, 0.5));
		vu = mix(vu, bouffee, a);
		couvre = mix(couvre, 1.0, a);
	}
	float a = couvre * opacite * force * smoothstep(0.0, 0.10, ou.y / max(taille.y, 0.001)) * smoothstep(1.5, 5.0, length(VERTEX));
	ALBEDO = vu / max(couvre, 0.001) * a;
	ALPHA = a;
}
