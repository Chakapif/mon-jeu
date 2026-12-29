// La glace de la fiole de givre (glace.gd) : elle perce le sol, se fendille, éclate en
// morceaux qui tombent, puis fond. Claire et sombre comme de la vraie glace : on voit le
// décor plié au travers, des fissures et des bulles à deux profondeurs, et du givre blanc
// au pied et sur les arêtes. Rien ne brille tout seul : la nuit, elle est sombre.
shader_type spatial;
render_mode cull_back, depth_draw_always, diffuse_burley, specular_schlick_ggx;

uniform sampler2D ecran : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D dedans : filter_linear_mipmap, repeat_enable;  // rouge : fissures ; vert : relief
uniform sampler2D nuages : filter_linear_mipmap, repeat_enable;
uniform vec3 trouble : source_color = vec3(0.50, 0.62, 0.68);
uniform vec3 givre : source_color = vec3(0.74, 0.79, 0.82);
uniform vec3 absorbe = vec3(3.4, 1.25, 0.8);  // par mètre : le rouge se perd d'abord
uniform float gx_time = 0.0;
uniform float stagger = 0.24;     // du premier au dernier sorti
uniform float rise_time = 0.11;
uniform float hold_time = 2.5;
uniform float leave_time = 2.0;   // tomber, puis fondre
uniform float height = 2.5;       // la plus grande lame, en mètres
uniform float faite_pour = 2.5;   // la même, à la fabrication du maillage
uniform float rayon = 5.0;
uniform float gravite = 11.0;

varying vec3 lieu;      // dans la lame, sans son mouvement
varying vec3 regard;    // de même
varying flat vec3 flanc;
varying float au_dessus;  // hauteur au-dessus du pied, en mètres
varying float fendu;
varying float fonte;
varying float hasard;

mat3 tourner(vec3 axe, float a) {
	float c = cos(a);
	float s = sin(a);
	float o = 1.0 - c;
	return mat3(
		vec3(o * axe.x * axe.x + c, o * axe.x * axe.y + axe.z * s, o * axe.x * axe.z - axe.y * s),
		vec3(o * axe.x * axe.y - axe.z * s, o * axe.y * axe.y + c, o * axe.y * axe.z + axe.x * s),
		vec3(o * axe.x * axe.z + axe.y * s, o * axe.y * axe.z - axe.x * s, o * axe.z * axe.z + c));
}

void vertex() {
	vec3 pied = CUSTOM0.xyz;
	hasard = CUSTOM0.w;
	float k = height / faite_pour;
	float t = gx_time - UV2.y * stagger;
	float sort = clamp(t / rise_time, 0.0, 1.0);
	float g = sort * (1.0 + 0.23 * (1.0 - sort));  // un peu d'élan, puis elle se cale
	float casse = t - rise_time - hold_time;
	fendu = smoothstep(-0.55, 0.0, casse);

	vec3 local = (VERTEX - pied) * k;
	lieu = local + hasard * 17.0;
	au_dessus = local.y;
	flanc = NORMAL;
	mat3 r = mat3(1.0);
	vec3 ou = pied + local * g;
	fonte = 0.0;
	if (casse > 0.0) {
		float h = CUSTOM1.w;
		float h2 = fract(h * 7.31 + hasard);
		float h3 = fract(h * 13.7 + hasard * 3.1);
		vec3 milieu = (CUSTOM1.xyz - pied) * k;
		vec3 vers = normalize(vec3(milieu.x, 0.0, milieu.z) + vec3(h - 0.5, 0.0, h2 - 0.5) * 0.5 + vec3(0.001));
		float saute = mix(0.1, 1.5, h3);
		float repos = 0.05 + UV2.x * 0.55;  // couché, il est à demi-épaisseur du sol
		float chute = max(pied.y + milieu.y - repos, 0.0);
		float vol = (saute + sqrt(saute * saute + 2.0 * gravite * chute)) / gravite;
		float tv = min(casse, vol);
		float glisse = tv + (1.0 - exp(-max(casse - vol, 0.0) * 6.0)) * 0.07;
		vec3 centre = pied + milieu + vers * mix(0.25, 1.35, h2) * glisse;
		centre.y += saute * tv - 0.5 * gravite * tv * tv;
		centre.xz *= min(1.0, (rayon - 0.35) / max(length(centre.xz), 0.01));
		vec3 axe = normalize(vec3(vers.z, (h - 0.5) * 0.7, -vers.x));
		// Un grand morceau se couche ; un petit roule.
		r = tourner(axe, (tv / vol) * mix(1.1, 1.8, h) + tv * mix(0.0, 5.0, h3) * (1.0 - smoothstep(0.05, 0.16, UV2.x)));
		// Il fond de l'extérieur, et s'affaisse.
		fonte = clamp((casse - vol - 0.12 - 0.4 * h2) / max(leave_time - vol - 0.55, 0.1), 0.0, 1.0);
		vec3 bout = r * ((VERTEX - pied) * k - milieu) * (1.0 - fonte * fonte);
		bout.y *= 1.0 - 0.75 * fonte;
		centre.y -= repos * fonte * 1.3;
		ou = centre + bout;
	}
	if (t <= 0.0 || fonte >= 1.0) {
		ou = pied;  // aucune surface : rien à dessiner
	}
	vec3 oeil = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	regard = transpose(r) * (ou - oeil);
	VERTEX = ou;
	NORMAL = r * NORMAL;
}

// Des bulles prises en colonnes, à la profondeur « p ».
float bulles(vec3 p, float net) {
	vec3 q = p * vec3(24.0, 13.0, 24.0);
	vec3 c = floor(q);
	float h = fract(sin(dot(c, vec3(12.99, 78.23, 37.72))) * 43758.5);
	float colonne = fract(sin(dot(floor(p.xz * 7.0), vec2(41.3, 17.9))) * 9517.3);
	float d = length(fract(q) - 0.5 - (vec3(h, fract(h * 9.0), fract(h * 23.0)) - 0.5) * 0.45);
	return smoothstep(0.26 * h, 0.26 * h - 0.09, d) * step(0.55, h) * step(0.5, colonne) * net;
}

void fragment() {
	vec3 n = normalize(flanc);
	vec3 v = normalize(regard);
	vec3 a_plat = normalize(cross(n, vec3(0.13, 0.31, 1.0)));
	vec3 debout = cross(n, a_plat);
	vec2 uv = vec2(dot(lieu, a_plat), dot(lieu, debout));
	// Le regard se redresse en entrant : ce qui est dedans se décale quand on tourne autour.
	vec3 entre = normalize(mix(v, -n, 0.45));
	vec2 decale = vec2(dot(entre, a_plat), dot(entre, debout)) / max(dot(entre, -n), 0.35);
	float loin = length(VERTEX);
	float net = 1.0 - smoothstep(7.0, 16.0, loin);

	float epais = UV2.x * 1.7 * clamp(abs(dot(n, v)) + 0.25, 0.0, 1.0);
	vec3 matiere = texture(dedans, uv * 0.8).rgb;
	float profond = texture(dedans, uv * 0.62 + decale * epais * 0.5 + 0.37).r;
	float coeur = texture(dedans, uv * 0.45 + decale * epais * 0.9 + 0.71).r;
	float fissures = clamp(matiere.r * 0.55 + profond * 0.7 + coeur * 0.45, 0.0, 1.0);
	// Avant d'éclater, elle blanchit de fentes.
	float eclate = smoothstep(0.62 - 0.42 * fendu, 0.75 - 0.42 * fendu, 1.0 - abs(texture(nuages, uv * 0.55 + hasard).r * 2.0 - 1.0)) * fendu;
	fissures = max(fissures, eclate * 0.8);
	float bulle = max(bulles(lieu + entre * 0.03, net), bulles(lieu + entre * (0.05 + epais * 0.6) + 3.7, net) * 0.7);

	float grain = texture(nuages, uv * 1.7 + 0.2).r;
	float fin = texture(nuages, uv * 6.1).r;
	float arete = smoothstep(0.10, 0.0, min(UV.x, 1.0 - UV.x)) * smoothstep(0.40, 0.62, grain * 0.6 + fin * 0.4);
	float en_bas = smoothstep(0.42, 0.02, au_dessus + (grain - 0.5) * 0.55);
	float pose = smoothstep(0.45, 0.9, n.y) * smoothstep(0.35, 0.6, grain) * 0.6;
	float blanc = clamp(max(max(en_bas, pose), arete * 0.75) * (0.55 + 0.75 * fin), 0.0, 1.0) * (1.0 - fonte);

	vec3 creux = a_plat * (matiere.g - texture(dedans, uv * 0.8 + vec2(0.012, 0.0)).g)
			+ debout * (matiere.g - texture(dedans, uv * 0.8 + vec2(0.0, 0.012)).g);
	vec3 bosse = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(creux, 0.0)).xyz * mix(1.6, 0.5, fonte)
			+ vec3(grain - 0.5, fin - 0.5, 0.0) * 0.16);
	NORMAL = bosse;

	vec2 plie = -bosse.xy * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, -1.0) * (0.05 + epais * 0.45) / max(loin, 1.0);
	vec3 fond = textureLod(ecran, clamp(SCREEN_UV + plie, vec2(0.002), vec2(0.998)), 0.0).rgb;
	float claire = (1.0 - blanc) * (1.0 - fissures * 0.72) * (1.0 - bulle * 0.6) * 0.86;
	vec3 passe = fond * exp(-absorbe * epais * 2.2) * claire;

	vec3 masse = trouble * mix(0.16, 0.34, clamp(epais * 3.0, 0.0, 1.0));
	ALBEDO = mix(mix(masse, givre * 0.8, clamp(fissures * 0.75 + bulle * 0.7, 0.0, 1.0)), givre, blanc);
	EMISSION = passe;
	ROUGHNESS = mix(mix(0.09, 0.34, fissures), 0.85, blanc);
	SPECULAR = mix(0.55, 0.25, blanc);
}
