// Ce que le souffle d'une explosion laisse au bord exact de sa zone : l'herbe
// se redresse d'un coup, se couche vers l'extérieur et brûle ; des mottes
// retombent en braises. Vraies formes, éclairées comme le décor.
// Le modèle est unique (scripts/beaux_sorts/souffle.gd) et ne dépend pas du rayon.
// VERTEX, NORMAL : autour du pied, x vers le bord, z le long du bord. UV : angle,
// recul du pied depuis le bord (m). UV2 : place sur le brin (0 pied, 1 pointe),
// genre (0 brin, 1 motte). COLOR : hasard. INSTANCE_CUSTOM.x : angle de la copie.
shader_type spatial;
render_mode cull_disabled, specular_disabled, shadows_disabled, skip_vertex_transform;

const int TRANCHES = 32;  // celles de sol.gd

uniform float rayon = 2.5;
uniform float pied = 0.0;            // hauteur du sol sous le centre
uniform vec4 releve[32];             // xyz : hauteur du sol à 1/3, 2/3 et 3/3 du rayon ; w : anneaux atteints
uniform float brins = 1.0;           // 0 : pas d'herbe à cet endroit (pierre, dalle)
uniform vec3 herbe : source_color = vec3(0.2, 0.18, 0.08);
uniform vec3 cendre : source_color = vec3(0.05, 0.045, 0.04);
uniform vec3 braise : source_color = vec3(1.0, 0.45, 0.1);
uniform vec3 braise_mourante : source_color = vec3(0.35, 0.06, 0.0);
uniform float duree_onde = 0.26;
uniform float duree_braises = 1.8;
uniform float duree = 7.0;
uniform float age = 0.0;

varying float v_long;
varying float v_genre;
varying float v_chaud;
varying vec3 v_alea;
varying vec3 v_haut;

float hauteur(vec4 r, float d) {
	return d < 1.0 ? mix(pied, r.x, d) : d < 2.0 ? mix(r.x, r.y, d - 1.0) : mix(r.y, r.z, min(d - 2.0, 1.0));
}

// Hauteur du sol, et 1 si le souffle arrive jusque-là (rien derrière un mur).
vec2 sol(vec2 p) {
	float tour = fract(atan(-p.x, -p.y) / TAU + 1.0) * float(TRANCHES);
	int i = int(tour) % TRANCHES;
	vec4 a = releve[i];
	vec4 b = releve[(i + 1) % TRANCHES];
	float d = length(p) / rayon * 3.0;
	return vec2(mix(hauteur(a, d), hauteur(b, d), fract(tour)), step(ceil(d - 0.01), min(a.w, b.w)));
}

void vertex() {
	float angle = UV.x + INSTANCE_CUSTOM.x;
	vec2 dehors = vec2(cos(angle), sin(angle));
	vec2 cote = vec2(-dehors.y, dehors.x);
	float r = rayon - UV.y;
	float d = clamp(r / rayon, 0.0, 1.0);
	float passe = age - duree_onde * (1.0 - sqrt(1.0 - min(d, 0.999)));  // depuis que l'onde est ici
	vec2 ici = sol(dehors * max(r, 0.0));
	float la = ici.y * step(0.15, r) * step(0.0, passe) * max(brins, UV2.y);
	float reste = 1.0 - smoothstep(duree * (0.5 + 0.3 * COLOR.r), duree * (0.7 + 0.3 * COLOR.r), age);

	vec3 p = VERTEX;
	vec3 n = NORMAL;
	if (UV2.y < 0.5) {
		// Dressée par le souffle, puis plaquée vers le bord ; elle tremble un peu.
		float dresse = 1.05 * exp(-passe * 6.0) + 0.12 * exp(-passe * 1.5) * sin(passe * 21.0 + COLOR.g * TAU);
		float c = cos(dresse);
		float s = sin(dresse);
		p.xy = vec2(p.x * c - p.y * s, p.x * s + p.y * c);
		n.xy = vec2(n.x * c - n.y * s, n.x * s + n.y * c);
		p *= smoothstep(0.0, 0.06, passe) * reste;
	} else {
		float vol = 0.25 + 0.35 * COLOR.g;  // la motte saute, et retombe à sa place
		float t = min(passe / vol, 1.0);
		p *= smoothstep(0.0, 0.05, passe) * reste;
		p.x -= 0.45 * (1.0 - t);
		p.y += 4.9 * vol * vol * t * (1.0 - t);
	}
	p *= la;
	vec2 place = dehors * (max(r, 0.0) + p.x) + cote * p.z;
	vec3 monde = (MODEL_MATRIX * vec4(place.x, (la > 0.0 ? sol(place).x : ici.x) + p.y, place.y, 1.0)).xyz;
	VERTEX = (VIEW_MATRIX * vec4(monde, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(dehors.x * n.x + cote.x * n.z, n.y, dehors.y * n.x + cote.y * n.z));
	// Un peu vers la caméra, sans bouger à l'image : une bosse du sol ne la mange pas.
	POSITION = PROJECTION_MATRIX * vec4(VERTEX * 0.985, 1.0);
	v_haut = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	v_long = UV2.x;
	v_genre = UV2.y;
	v_alea = COLOR.rgb;
	v_chaud = 1.0 - smoothstep(0.15, 0.5 + 0.5 * COLOR.b, passe / duree_braises);
}

void fragment() {
	float chaud = v_chaud * (0.8 + 0.2 * sin(age * 9.0 + v_alea.g * TAU));
	// Paille sèche au pied, noircie vers la pointe ; un brin sur trois est tout noir.
	float noirci = max(smoothstep(0.45, 0.95, v_long + 0.4 * (v_alea.g - 0.5)), step(0.66, v_alea.r));
	vec3 matiere = mix(herbe * (0.55 + 0.9 * v_alea.g), cendre, noirci);
	float feu = smoothstep(0.45, 1.0, v_long) * step(0.35, v_alea.b);
	if (v_genre > 0.5) {
		matiere = cendre * (0.7 + 1.6 * v_alea.r);
		feu = smoothstep(0.25, 0.9, v_long);  // quelques faces seulement rougeoient
	} else {
		NORMAL = normalize(mix(NORMAL, v_haut, 0.6));
	}
	ALBEDO = matiere;
	ROUGHNESS = 1.0;
	EMISSION = mix(braise_mourante, braise, chaud) * feu * chaud;  // plus fort, l'orange virerait au jaune
}
