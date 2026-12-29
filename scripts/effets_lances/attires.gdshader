// Aimant : cailloux, mottes de terre et ferraille tremblent, s'arrachent du sol, filent
// en spirale et se tassent au centre d'un coup sec. Quand il lâche, tout retombe en tas.
//   place : le départ, au sol ; échelle : la taille (m)
//   INSTANCE_CUSTOM : sa place dans l'amas (m, depuis le cœur), puis retard (s)
//   COLOR : r, g : tirages ; b : pierre (0), motte (0,5) ou fer (1)
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D pierre : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D terre : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D herbe : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 pied = vec3(0.0);  // le sol, sous le cœur ; NODE_POSITION_WORLD donne chaque caillou
uniform float age = 0.0;
uniform float hauteur = 1.2;    // du cœur, au-dessus du sol
uniform float voyage_s = 0.55;
uniform float rassemble_s = 0.9; // tout est arrivé : le choc
uniform float tient_s = 1.5;
uniform float reste_s = 3.0;    // après la chute
uniform float gravite = 14.0;

varying float fer;
varying float motte;
varying float gazon;  // le dessus d'une motte garde son herbe
varying float nuance;

void vertex() {
	float taille = length(MODEL_MATRIX[0].xyz);
	vec3 depart = MODEL_MATRIX[3].xyz - pied;
	float t = max(age - INSTANCE_CUSTOM.w, 0.0);
	float s = clamp(t / voyage_s, 0.0, 1.0);
	float va = s * s * s * 0.65 + s * s * 0.35;

	vec3 amas = INSTANCE_CUSTOM.xyz;
	float tour = age * 2.2;
	amas = vec3(amas.x * cos(tour) - amas.z * sin(tour), amas.y, amas.x * sin(tour) + amas.z * cos(tour));
	// Encore lâche, puis tassé d'un coup : l'amas sonne et s'arrête.
	float apres = max(age - rassemble_s, 0.0);
	amas *= mix(1.7, 1.0, smoothstep(rassemble_s - 0.12, rassemble_s, age));
	amas *= 1.0 + 0.24 * sin(apres * 42.0) * exp(-apres * 8.0) + 0.04 * sin(age * 38.0 + COLOR.r * 40.0);
	vec3 coeur = vec3(0.0, hauteur, 0.0) + amas;

	float a = va * mix(0.9, 1.9, COLOR.g);
	vec3 tournant = vec3(depart.x * cos(a) - depart.z * sin(a), depart.y, depart.x * sin(a) + depart.z * cos(a));
	vec3 ou = mix(tournant, coeur, va);
	ou.y += sin(s * PI) * mix(0.15, 0.7, COLOR.r);
	// Il tremble avant de partir.
	float tremble = (1.0 - smoothstep(0.0, 0.05, t)) * smoothstep(0.0, INSTANCE_CUSTOM.w + 0.01, age);
	ou += vec3(sin(age * 90.0 + COLOR.r * 50.0), abs(sin(age * 70.0 + COLOR.g * 50.0)), 0.0) * 0.035 * tremble;

	// Lâché : il tombe, roule un peu, et finit en tas.
	float chute = max(age - tient_s - COLOR.r * 0.12, 0.0);
	float sol = taille * 0.25 + 0.22 * COLOR.g * (1.0 - COLOR.r);
	float dure = sqrt(2.0 * max(coeur.y - sol, 0.0) / gravite);
	if (chute > 0.0) {
		float roule = 1.0 - exp(-chute * 5.0);
		ou = vec3(coeur.x, max(coeur.y - 0.5 * gravite * chute * chute, sol), coeur.z);
		ou.xz += normalize(amas.xz + vec2(0.001)) * roule * mix(0.15, 1.1, COLOR.r);
		ou.y -= taille * 1.6 * smoothstep(reste_s * 0.75, reste_s, chute + COLOR.g * 0.4);
	}
	float bouge = s * (1.0 - smoothstep(0.0, dure + 0.15, chute));
	float angle = COLOR.g * TAU + min(t, voyage_s) * mix(6.0, 16.0, COLOR.r) + min(chute, dure + 0.1) * 7.0;
	mat3 rx = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(angle), sin(angle)), vec3(0.0, -sin(angle), cos(angle)));
	float autre = angle * 0.7 + COLOR.r * TAU;
	mat3 rz = mat3(vec3(cos(autre), sin(autre), 0.0), vec3(-sin(autre), cos(autre), 0.0), vec3(0.0, 0.0, 1.0));
	mat3 r = rx * rz;
	fer = step(0.75, COLOR.b);
	motte = step(0.25, COLOR.b) - fer;
	gazon = motte * smoothstep(0.35, 0.75, NORMAL.y);
	// La ferraille : des éclats minces et longs.
	vec3 etire = mix(vec3(mix(0.7, 1.2, COLOR.g), 0.75, 1.0), vec3(0.22, 0.35, 1.7), fer);
	etire *= 1.0 + vec3(0.0, 0.0, 0.5) * bouge;  // étiré par la vitesse
	NORMAL = normalize(r * (NORMAL / etire));
	VERTEX = r * (VERTEX * etire) + (ou - depart) / taille;
	nuance = mix(0.65, 1.1, COLOR.g);
}

void fragment() {
	vec3 roche = texture(pierre, UV * 0.3 + nuance).rgb * 0.85;
	vec3 sol = texture(terre, UV * 0.4 + nuance).rgb * vec3(0.82, 0.76, 0.70);
	sol = mix(sol, texture(herbe, UV * 0.5 + nuance).rgb * vec3(0.36, 0.46, 0.33), gazon);
	// Du métal sombre et rouillé : le noir reste aux sorts du vide.
	vec3 acier = mix(vec3(0.17, 0.155, 0.14), vec3(0.23, 0.14, 0.08), smoothstep(0.35, 0.6, roche.r));
	ALBEDO = mix(mix(roche, sol, motte), acier, fer) * nuance;
	ROUGHNESS = mix(1.0, 0.35, fer);
	SPECULAR = mix(0.2, 0.7, fer);
}
