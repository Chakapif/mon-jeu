// Le bouclier magique : une paroi de glace si fine qu'on voit au travers. Le givre y monte
// en fougères depuis le sol ; un coup la fêle ; quand elle cède, elle part en plaques.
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

varying vec3 dehors;
varying float hasard;

mat3 tour(vec3 axe, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	vec3 a = normalize(axe);
	return mat3(c + a * a.x * (1.0 - c) + vec3(0.0, a.z, -a.y) * s,
			c * vec3(0.0, 1.0, 0.0) + a * a.y * (1.0 - c) + vec3(-a.z, 0.0, a.x) * s,
			c * vec3(0.0, 0.0, 1.0) + a * a.z * (1.0 - c) + vec3(a.y, -a.x, 0.0) * s);
}

void vertex() {
	vec3 centre = COLOR.rgb * 2.0 - 1.0;
	hasard = COLOR.a;
	float brise = step(0.0001, eclate);
	dehors = normalize(VERTEX);
	// Entière, ses plaques se touchent ; brisée, chacune garde sa courbure.
	vec3 ici = (dehors - centre) * mix(1.0, 0.96, brise);
	mat3 tourne = tour(vec3(hasard - 0.5, centre.z, -centre.x + 0.01), eclate * (4.0 + 9.0 * hasard) * force);
	vec3 loin = centre * (0.05 * coup * hasard + eclate * (1.6 + 2.6 * hasard) * force) - vec3(0.0, 3.6, 0.0) * eclate * eclate;
	VERTEX = centre + tourne * ici + loin + 0.012 * fin * sin(TIME * 40.0 + hasard * 60.0) * centre;
	NORMAL = tourne * dehors;
}

float crete(float n) {
	return 1.0 - abs(n * 2.0 - 1.0);
}

void fragment() {
	vec3 n = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	float biais = pow(1.0 - abs(dot(n, VIEW)), 3.0);
	vec2 ici = vec2(atan(dehors.z, dehors.x) / TAU * 5.0, dehors.y * 1.1);
	float gros = texture(nuages, ici * 0.5).r;
	float fines = texture(nuages, ici * vec2(2.6, 1.5) + gros * 0.3).r;
	float fougere = pow(crete(texture(nuages, ici * vec2(1.3, 0.8) + (fines - 0.5) * 0.12).r), 3.0);
	// Épais au ras du sol, il laisse le visage et le regard libres.
	float bas = 1.0 - smoothstep(-0.95, 0.45, dehors.y + (gros - 0.5) * 0.9);
	float haut = (dehors.y + 1.0) * 0.5;
	float la = smoothstep(0.0, 0.12, leve * 1.25 - haut - 0.12 * fines);
	float couvre = clamp(bas * (0.35 + 0.9 * fougere) + 0.55 * fougere * smoothstep(0.35, 0.7, gros), 0.0, 1.0);
	// Les fêlures partent du coup et zigzaguent ; elles ne se voient que quand elle souffre.
	float brise = step(0.0001, eclate);
	float cap = dot(dehors, normalize(frappe));
	float pres = smoothstep(-0.15, 0.95, cap + (gros - 0.5) * 0.5);
	float souffre = clamp(max(coup * pres, max(fin * 0.85, brise)), 0.0, 1.0);
	float grain = texture(nuages, ici * 6.5).r;
	float trou = min(UV.x, min(UV.y, 1.0 - UV.x - UV.y)) + 0.16 * (fines - 0.5) + 0.07 * (grain - 0.5);
	float felure = (1.0 - smoothstep(0.0, mix(0.012, 0.028, hasard), abs(trou - 0.02)))
			* smoothstep(1.0 - souffre, 1.2 - souffre, hasard * 0.5 + 0.4) * (FRONT_FACING ? 1.0 : 0.3);
	// Là où le coup a porté, la glace blanchit en étoile.
	float etoile = coup * smoothstep(0.80, 1.0, cap + (fines - 0.5) * 0.22 + (grain - 0.5) * 0.10);
	float front = exp(-abs(leve * 1.25 - haut) * 14.0) * (1.0 - smoothstep(0.9, 1.0, leve));

	NORMAL = normalize(n + (vec3(fines, gros, 0.5) - 0.5) * 0.5 * couvre);
	ALBEDO = mix(glace, givre, clamp(couvre + felure + etoile, 0.0, 1.0));
	ROUGHNESS = mix(0.08, 0.55, couvre);
	SPECULAR = 0.7;
	EMISSION = givre * (0.10 * biais + 0.28 * felure + 0.18 * etoile + 0.30 * front + 0.12 * coup * couvre);
	float a = 0.035 + 0.55 * biais + 0.62 * couvre + 0.70 * felure + 0.75 * etoile + 0.4 * front;
	a *= 1.0 - brise * (1.0 - smoothstep(0.0, 0.03, trou));  // les morceaux ont des bords cassés
	ALPHA = clamp(a, 0.0, 0.92) * la * (1.0 - smoothstep(efface * 0.4, efface, eclate)) * (FRONT_FACING ? 1.0 : 0.55);
}
