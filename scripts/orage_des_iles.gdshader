shader_type spatial;
// Les nuages d'orage des îles fermées (orage_des_iles.gd). Chaque bouffée tourne vers la caméra et
// se modèle comme une boule bosselée : claire dessus, presque noire dessous. INSTANCE_CUSTOM :
// place dans le bruit (r, g), heure de sa lueur (b), ton (a).
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec3 sombre = vec3(0.035, 0.042, 0.065);
uniform vec3 clair = vec3(0.26, 0.29, 0.37);
uniform vec3 lueur = vec3(0.62, 0.74, 1.0);
uniform float densite = 0.0;
uniform float alerte = 0.0;       // 1 : quelqu'un arrive en volant
uniform vec3 eclat_en = vec3(0.0); // d'où part l'éclair qui tombe, dans le monde
uniform float eclat = 0.0;
varying flat vec4 sort;
varying float touche;
void vertex() {
	sort = INSTANCE_CUSTOM;
	vec3 large = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
	vec3 centre = MODEL_MATRIX[3].xyz + vec3(sin(TIME * 0.11 + sort.b * 6.28), 0.0, cos(TIME * 0.09 + sort.a * 6.28)) * 1.6;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * large.x, INV_VIEW_MATRIX[1] * large.y, INV_VIEW_MATRIX[2], vec4(centre, 1.0));
	touche = eclat * smoothstep(18.0, 2.0, distance(centre, eclat_en));
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 ici = UV * 0.42 + sort.rg * 7.0;
	float gros = texture(bruit, ici + TIME * vec2(0.006, 0.002)).r;
	float fin = texture(bruit, ici * 2.9 - TIME * vec2(0.011, 0.004)).r;
	float n = gros * 0.65 + fin * 0.35;
	float r = length(p);
	float corps = smoothstep(0.0, 0.34, 1.0 - r + (n - 0.62) * 1.1) * smoothstep(1.0, 0.82, r);
	// La boule, puis ses bosses : la pente du bruit penche la surface.
	float e = 0.02;
	vec2 pente = vec2(texture(bruit, ici + vec2(e, 0.0)).r - gros, texture(bruit, ici + vec2(0.0, e)).r - gros) / e;
	vec3 nor = normalize(vec3(p.x, -p.y, sqrt(max(1.0 - r * r, 0.05))) - vec3(pente.x, -pente.y, 0.0) * 0.16);
	vec3 ciel = normalize((VIEW_MATRIX * vec4(0.25, 1.0, 0.15, 0.0)).xyz);
	float jour = clamp(dot(nor, ciel) * 0.5 + 0.5, 0.0, 1.0);
	vec3 col = mix(sombre, clair, jour * jour * (0.45 + 0.75 * n)) * mix(0.75, 1.2, sort.a);
	// Une lueur monte dedans, chacune à son heure ; plus souvent en alerte. Jamais deux coups de suite.
	float periode = mix(8.0, 3.2, alerte);
	float moment = fract(TIME / periode + sort.b) * periode / 1.1;
	float pouls = moment < 1.0 ? sin(moment * PI) : 0.0;
	float dedans = max(1.0 - length(p - vec2(sort.r - 0.5, 0.25)) * 1.1, 0.0);
	col += lueur * dedans * dedans * n * (pouls * mix(0.45, 0.9, alerte) + touche * 1.6);
	ALBEDO = col;
	// Tout près, la bouffée s'efface : on ne traverse pas un mur.
	ALPHA = corps * densite * 0.94 * smoothstep(3.0, 13.0, -VERTEX.z);
}
