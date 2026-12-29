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
// Les bouffées, calculées une fois par colonne : où est leur milieu, comment elles penchent,
// leur case dans la planche, et ce qu'elles couvrent.
varying flat vec4 pose_a;   // milieu (x, y), cosinus et sinus divisés par la taille
varying flat vec4 pose_b;
varying flat vec4 pose_c;
varying flat vec4 pose_d;
varying flat vec4 cases_ab; // le coin de leur case, sur 8
varying flat vec4 cases_cd;
varying flat vec4 opaques;
varying flat vec4 grosses;

void vertex() {
	vec4 t = INSTANCE_CUSTOM;
	float w = travail_a(t.y);
	float jaillit = age >= 0.0 ? 1.0 + 0.9 * smoothstep(0.0, 0.12, age) : 1.0;
	force = dans_la_limite(MODEL_MATRIX[3].xyz) * smoothstep(0.35 * t.x, 0.35 * t.x + 0.3, w) * step(mix(depart_m, portee, t.y), bout_m);
	float sort = t.z;
	vec3 haut = normalize(MODEL_MATRIX[1].xyz);
	vec3 droite = normalize(cross(haut, INV_VIEW_MATRIX[2].xyz) + vec3(0.0001));
	taille = vec2(large_m * mix(0.8, 1.4, t.z), hauteur_m * mix(0.45, 1.0, t.w) * mix(0.25, 1.0, w) * jaillit) * step(0.001, force);
	ou = vec2((UV.x - 0.5) * taille.x * TOILE, (1.0 - UV.y) * taille.y);
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = MODEL_MATRIX[3].xyz + haut * ou.y + droite * ou.x;
	vec4 pose[BOUFFEES];
	vec2 coin[BOUFFEES];
	vec4 couvrent = vec4(0.0);
	vec4 larges = vec4(1.0);
	for (int i = 0; i < BOUFFEES; i++) {
		float rang = sort * 7.3 + float(i) / float(BOUFFEES) + TIME * mix(0.35, 0.5, sort);
		float u = fract(rang);  // de 0, au ras du sol, à 1, tout en haut
		float tirage = fract(sort * 13.1 + float(i) * 0.618 + floor(rang) * 0.37);
		float grosse = max(taille.x * mix(1.0, 2.1, pow(u, 0.7)), 0.001);
		float angle = (tirage - 0.5) * 2.2 + u * tourbillon * 2.0;
		float n = floor(8.0 + u * 42.0);
		pose[i] = vec4(taille.x * (tourbillon * 0.45 * u * sin(u * 6.0 + sort * 40.0 + TIME) + (tirage - 0.5) * 0.25), taille.y * mix(0.12, 0.8, u),
			cos(angle) / grosse, sin(angle) / grosse);
		coin[i] = vec2(mod(n, 8.0), floor(n / 8.0));
		couvrent[i] = smoothstep(0.0, 0.12, u) * pow(1.0 - u, 0.8);
		larges[i] = grosse;
	}
	pose_a = pose[0];
	pose_b = pose[1];
	pose_c = pose[2];
	pose_d = pose[3];
	cases_ab = vec4(coin[0], coin[1]);
	cases_cd = vec4(coin[2], coin[3]);
	opaques = couvrent;
	grosses = larges;
}

// Une bouffée par-dessus les autres. [param net] : pixels de la planche par mètre d'écran.
void souffler(vec2 ici, vec4 pose, vec2 case_ici, float opaque, float grosse, float net, inout vec3 vu, inout float couvre) {
	vec2 q = ici - pose.xy;
	vec2 coin = vec2(q.x * pose.z - q.y * pose.w, -q.x * pose.w - q.y * pose.z);
	if (max(abs(coin.x), abs(coin.y)) < 0.49) {
		vec4 t = textureLod(planche, (coin + 0.5 + case_ici) / 8.0, max(log2(net / grosse), 0.0));
		float a = clamp(t.a * 1.4, 0.0, 1.0) * opaque;
		// Le haut de chaque bouffée prend le jour.
		vu = mix(vu, teinte * (0.45 + 1.5 * t.r + 0.3 * clamp(q.y / grosse, -0.5, 0.5)), a);
		couvre = mix(couvre, 1.0, a);
	}
}

void fragment() {
	float pixel = max(length(dFdx(ou)), length(dFdy(ou)));
	float case_px = float(textureSize(planche, 0).x) / 8.0;
	vec3 vu = vec3(0.0);
	float couvre = 0.0;
	float net = case_px * pixel;
	souffler(ou, pose_a, cases_ab.xy, opaques.x, grosses.x, net, vu, couvre);
	souffler(ou, pose_b, cases_ab.zw, opaques.y, grosses.y, net, vu, couvre);
	souffler(ou, pose_c, cases_cd.xy, opaques.z, grosses.z, net, vu, couvre);
	souffler(ou, pose_d, cases_cd.zw, opaques.w, grosses.w, net, vu, couvre);
	float a = couvre * opacite * force * smoothstep(0.0, 0.10, ou.y / max(taille.y, 0.001)) * smoothstep(1.5, 5.0, length(VERTEX));
	ALBEDO = vu / max(couvre, 0.001) * a;
	ALPHA = a;
}
