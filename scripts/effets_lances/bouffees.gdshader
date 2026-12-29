// Fumée, terre soulevée, brume : toutes les bouffées d'un effet en un seul dessin, sans
// aucun calcul du processeur. Une bouffée par instance :
//   place : son départ ; échelle x : taille (m) ; y : durée (s) ; z : 1 + tirage
//   INSTANCE_CUSTOM : trajet jusqu'à l'arrêt (m), puis retard (s) ; COLOR : teinte.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 8 × 8 images
uniform sampler2D nuages : filter_linear_mipmap, repeat_enable;
uniform vec3 pied = vec3(0.0);     // le sol, au centre de l'effet
uniform vec3 pente = vec3(0.0, 1.0, 0.0);  // la normale du sol
uniform float age = 0.0;
uniform float arrive_s = 0.4;      // temps pour faire l'essentiel du trajet
uniform float monte = 0.3;         // m/s
uniform vec3 vent = vec3(0.0);     // m/s, une fois qu'elle commence à partir : avant, elle reste sur la zone
uniform float tourne = 0.0;        // rad/s autour du centre de l'effet
uniform float gonfle = 0.5;        // part de taille gagnée en vieillissant
uniform float usure = 0.75;        // elle se troue avant de disparaître
uniform float ouverture = 0.06;    // part de sa vie pour paraître
uniform float part_a = 0.5;        // part de sa vie où elle commence à partir
uniform float lumiere = 1.65;      // celle de la carte
uniform float braise = 0.0;        // lueur du feu dans la fumée, au début
// Le héros du joueur : la fumée s'ouvre autour de lui, vu de la caméra.
uniform vec3 heros = vec3(0.0);
uniform float degage = 0.0;        // en mètres ; 0 : elle ne s'ouvre pas

varying float vie;
varying float image;
varying float tirage;
varying float pres;
varying float au_dessus;  // hauteur au-dessus du sol (m)
varying vec2 coin;

void vertex() {
	float taille = length(MODEL_MATRIX[0].xyz);
	float duree = length(MODEL_MATRIX[1].xyz);
	tirage = length(MODEL_MATRIX[2].xyz) - 1.0;
	float t = max(age - INSTANCE_CUSTOM.w, 0.0);
	vie = clamp(t / duree, 0.0, 1.0);
	float va = 1.0 - exp(-3.0 * t / arrive_s);
	vec3 ou = MODEL_MATRIX[3].xyz + INSTANCE_CUSTOM.xyz * va - pied;
	float a = tourne * t;
	ou = vec3(ou.x * cos(a) - ou.z * sin(a), ou.y, ou.x * sin(a) + ou.z * cos(a));
	ou += pied + vent * duree * max(vie - part_a, 0.0) * 1.8 + vec3(0.0, monte * t, 0.0);
	float grand = taille * mix(0.4, 1.0, va) * (1.0 + gonfle * vie);
	grand *= step(0.0001, t) * step(vie, 0.999);

	float angle = tirage * TAU + (tirage - 0.5) * 0.7 * t;
	coin = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * VERTEX.xy;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ou, 1.0));
	VERTEX = vec3(coin * grand, 0.0);
	au_dessus = dot(ou + INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y - pied, pente);
	// Rapprochée d'une part de sa taille, sans changer l'image : le sol ne la tranche plus.
	float loin = -(MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z;
	float rapproche = clamp((loin - grand * 0.3) / max(loin, 0.01), 0.3, 1.0);
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * rapproche, 1.0);
	// Va-et-vient dans la planche : jamais de saut.
	image = abs(mod(tirage * 126.0 + t * 11.0, 126.0) - 63.0);
	pres = smoothstep(0.8, 3.0, loin);  // tout contre la caméra, elle s'efface
}

vec4 lire(float n, vec2 uv) {
	n = clamp(floor(n), 0.0, 63.0);
	return texture(planche, (uv + vec2(mod(n, 8.0), floor(n / 8.0))) / 8.0);
}

void fragment() {
	vec2 uv = (UV - 0.5) * 0.74 + 0.5;  // les bords de chaque image sont vides
	vec4 t = mix(lire(image, uv), lire(image + 1.0, uv), fract(image));
	float n = texture(nuages, UV * 0.42 + tirage * 3.7 + vec2(0.0, vie * 0.12)).r;
	float rond = 1.0 - smoothstep(0.24, 0.5, length(UV - 0.5) + (n - 0.5) * 0.34);
	float matiere = clamp(t.a * (0.45 + 1.1 * n) * 1.5, 0.0, 1.0) * rond;
	float troue = usure * vie * vie;
	float a = smoothstep(troue, troue + 0.55, matiere) * COLOR.a * pres;
	a *= smoothstep(0.0, ouverture, vie) * (1.0 - smoothstep(part_a, 1.0, vie));

	a *= smoothstep(-0.45, 0.25, au_dessus);  // elle se fond dans l'herbe

	if (degage > 0.0) {
		vec3 h = (VIEW_MATRIX * vec4(heros, 1.0)).xyz;
		vec2 ecart = VERTEX.xy * (h.z / min(VERTEX.z, -0.01)) - h.xy;  // à la distance du héros
		float ouvert = smoothstep(degage * 0.4, degage, length(ecart * vec2(1.0, 0.6)));
		a *= mix(1.0, mix(0.06, 1.0, ouvert), smoothstep(h.z - 1.6, h.z - 0.4, VERTEX.z));
	}

	// Éclairée par le haut, creusée par ses volutes.
	float clarte = clamp(0.42 + coin.y * 0.75 + (t.r - 0.45) * 0.9 + (n - 0.5) * 0.9, 0.0, 1.0);
	ALBEDO = COLOR.rgb * mix(0.38, 1.22, clarte) * lumiere;
	ALBEDO += vec3(1.0, 0.34, 0.07) * braise * exp(-vie * 7.0) * smoothstep(0.35, 0.8, n) * (1.0 - clarte) * 2.4;
	ALPHA = clamp(a, 0.0, 1.0);
}
