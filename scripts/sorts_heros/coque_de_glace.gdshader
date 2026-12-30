// Le bouclier magique : des lames de glace brisée qui flottent autour du héros et tournent
// lentement. Pas de cloche : entre deux lames, on voit au travers. Un coup les serre et les
// blanchit là où il porte ; quand le bouclier cède, elles partent.
// Le maillage (effets_sorts_heros.gd, souffler_la_coque) est une sphère lisse, déjà coupée en
// plaques : COLOR.rgb : centre de la plaque, COLOR.a : tirage, UV : place entre ses bords.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, specular_schlick_ggx, diffuse_lambert;

uniform sampler2D nuages : filter_linear_mipmap, repeat_enable;
uniform vec3 givre : source_color = vec3(0.72, 0.80, 0.85);
uniform vec3 glace : source_color = vec3(0.20, 0.33, 0.42);
uniform float leve = 1.0;     // de 0 à 1 : la glace monte du sol
uniform float coup = 0.0;     // 1 : un coup vient de frapper
uniform float fin = 0.0;      // 1 : elle va céder
uniform float eclate = 0.0;   // secondes depuis qu'elle a éclaté
uniform vec3 frappe = vec3(0.0, 0.0, 1.0);  // d'où vient le dernier coup, vu du centre
uniform float force = 1.0;
uniform float efface = 0.8;
uniform float garnie = 0.62;  // part des plaques gardées : le reste est du vide
uniform float ronde = 0.22;   // tour par seconde, en radians
uniform float lueur = 1.0;    // la lueur froide de la glace : plus haut, on la lit mieux la nuit
uniform float reflet = 0.0;   // 1 : des éclats plus vrais, facettes nettes qui accrochent la lumière
uniform float choc = 1.0;     // la force de l'éclat quand un coup porte

varying vec3 dehors;
varying vec3 vers;      // la même place, une fois tournée : d'où viennent les coups
varying float hasard;
varying float autre;

mat3 tour(vec3 axe, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	vec3 a = normalize(axe);
	return mat3(c * vec3(1.0, 0.0, 0.0) + a * a.x * (1.0 - c) + vec3(0.0, a.z, -a.y) * s,
			c * vec3(0.0, 1.0, 0.0) + a * a.y * (1.0 - c) + vec3(-a.z, 0.0, a.x) * s,
			c * vec3(0.0, 0.0, 1.0) + a * a.z * (1.0 - c) + vec3(a.y, -a.x, 0.0) * s);
}

void vertex() {
	vec3 centre = COLOR.rgb * 2.0 - 1.0;
	hasard = COLOR.a;
	autre = fract(hasard * 13.7);
	dehors = normalize(VERTEX);
	// Chaque lame flotte à sa distance, un peu de travers, et respire ; un coup les resserre.
	float libre = 1.0 - 0.7 * coup;
	mat3 tourne = tour(vec3(hasard - 0.5, centre.z, -centre.x + 0.01),
			libre * (0.5 * (autre - 0.5) + 0.07 * sin(TIME * 0.9 + hasard * 50.0)) + eclate * (4.0 + 9.0 * hasard) * force);
	vec3 loin = centre * (libre * (0.16 * (autre - 0.6) + 0.02 * sin(TIME * 1.3 + hasard * 90.0)) + eclate * (1.6 + 2.6 * hasard) * force)
			- vec3(0.0, 3.6, 0.0) * eclate * eclate;
	vec3 ici = centre + tourne * (dehors - centre) + loin + 0.012 * fin * sin(TIME * 40.0 + hasard * 60.0) * centre;
	mat3 manege = tour(vec3(0.0, 1.0, 0.0), TIME * ronde);
	vers = manege * dehors;
	VERTEX = manege * ici * step(fract(hasard * 5.3), garnie);  // une plaque absente ne se dessine pas
	NORMAL = manege * tourne * mix(centre, dehors, 0.35);       // presque plate : de la glace, pas une bulle
}

float crete(float n) {
	return 1.0 - abs(n * 2.0 - 1.0);
}

void fragment() {
	vec3 n = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	float biais = pow(1.0 - abs(dot(n, VIEW)), 2.0);
	vec2 ici = vec2(atan(dehors.z, dehors.x) / TAU * 5.0, dehors.y * 1.1);
	float gros = texture(nuages, ici * 0.5).r;
	float fines = texture(nuages, ici * vec2(2.6, 1.5) + gros * 0.3).r;
	float grain = texture(nuages, ici * 6.5).r;
	float fougere = pow(crete(texture(nuages, ici * vec2(1.3, 0.8) + (fines - 0.5) * 0.12).r), 3.0);
	// Une lame cassée : son contour mord dans la plaque, jamais deux fois pareil.
	float trou = min(UV.x, min(UV.y, 1.0 - UV.x - UV.y)) + 0.20 * (fines - 0.5) + 0.07 * (grain - 0.5);
	float bord = trou - mix(0.03, 0.12, autre);
	float lame = smoothstep(0.0, max(fwidth(bord), 0.004), bord);
	float tranche = 1.0 - smoothstep(0.0, 0.035, bord);     // l'épaisseur prend la lumière
	float gele = (1.0 - smoothstep(0.0, 0.16, bord)) * (0.35 + 0.65 * fines);  // givrée vers le bord
	float haut = (dehors.y + 1.0) * 0.5;
	float la = smoothstep(0.0, 0.12, leve * 1.25 - haut - 0.12 * fines);
	float couvre = clamp(0.55 * gele + 0.6 * fougere * smoothstep(0.35, 0.7, gros), 0.0, 1.0);
	// Elle se fêle là où le coup porte, et partout quand elle va céder.
	float cap = dot(vers, normalize(frappe));
	float pres = smoothstep(-0.15, 0.95, cap + (gros - 0.5) * 0.5);
	float souffre = clamp(max(coup * pres, fin * 0.85), 0.0, 1.0);
	float felure = (1.0 - smoothstep(0.0, 0.05, abs(crete(fines * 0.7 + grain * 0.3) - 0.9))) * souffre;
	float etoile = coup * smoothstep(0.72, 1.0, cap + (fines - 0.5) * 0.22 + (grain - 0.5) * 0.10);
	float front = exp(-abs(leve * 1.25 - haut) * 14.0) * (1.0 - smoothstep(0.9, 1.0, leve));

	NORMAL = normalize(n + (vec3(fines, gros, grain) - 0.5) * (0.45 + 0.5 * reflet));
	ALBEDO = mix(glace, givre, clamp(couvre + tranche + felure + etoile, 0.0, 1.0));
	ROUGHNESS = mix(mix(0.06, 0.5, couvre), 0.02 + 0.2 * couvre, reflet);
	SPECULAR = mix(0.8, 1.0, reflet);
	// La tranche des lames garde une lueur froide : de nuit, on voit encore qu'on est protégé.
	EMISSION = mix(givre, vec3(0.55, 0.75, 1.0), 0.5) * (lueur * (0.10 * biais + 0.32 * tranche + 0.30 * front)
			+ choc * (0.25 * felure + 0.22 * etoile + 0.12 * coup * couvre + 0.35 * coup * pres * tranche));
	float a = 0.10 + 0.20 * reflet * tranche + 0.30 * biais + 0.45 * couvre + 0.45 * tranche + 0.45 * felure + 0.6 * etoile + 0.4 * front;
	ALPHA = clamp(a, 0.0, 0.92) * lame * la * (1.0 - smoothstep(efface * 0.4, efface, eclate)) * (FRONT_FACING ? 1.0 : 0.7);
}
