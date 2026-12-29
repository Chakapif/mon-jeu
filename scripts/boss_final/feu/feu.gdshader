// De vraies flammes, ou de la fumée : des images animées plantées debout au sol, tournées
// vers la caméra, le pied au ras du sol. INSTANCE_CUSTOM : angle (en rond), départ de
// l'animation, taille, rang. Rien ne dépasse « hauteur ».
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 cases = vec2(16.0, 4.0);
uniform float hauteur = 2.5;
uniform float etale = 0.95;      // largeur, par mètre de haut
uniform float force = 1.0;       // de 0 à 1 : elles prennent, ou s'éteignent
uniform float rayon = -1.0;      // en rond autour du nœud ; négatif : chacune à sa place
uniform float rayon_max = 30.0;
uniform float epaisseur = 1.0;   // le rond va de « rayon » à autant vers le dedans
uniform float opacite = 0.9;
uniform float age = -1.0;        // une seule fois, sur « vie_s » (éruption) ; sinon en boucle
uniform float vie_s = 1.0;
uniform float premiere = 0.0;    // l'image de départ, quand elle ne joue qu'une fois
uniform float monte_m = 0.0;     // et elle monte d'autant pendant ce temps
// 1 : ces trois teintes remplacent celles des images.
uniform float recolore = 0.0;
uniform vec3 sombre : source_color = vec3(0.42, 0.07, 0.01);
uniform vec3 milieu : source_color = vec3(1.0, 0.42, 0.06);
uniform vec3 clair : source_color = vec3(1.0, 0.84, 0.46);

varying float v_image;
varying float v_force;

void vertex() {
	vec4 t = INSTANCE_CUSTOM;
	vec3 ici = MODEL_MATRIX[3].xyz;
	float la = 1.0;
	if (rayon >= 0.0) {
		float r = max(rayon - epaisseur * t.z, 0.0);
		ici = (MODEL_MATRIX * vec4(cos(t.x * TAU) * r, 0.0, sin(t.x * TAU) * r, 1.0)).xyz;
		// Autant au mètre, petit ou grand.
		la = smoothstep(0.0, 0.03, max(rayon / rayon_max, 0.05) - t.w);
	}
	float vieux = clamp(age / vie_s, 0.0, 1.0);
	float taille = hauteur * mix(0.65, 1.0, fract(t.z * 7.3 + t.y)) * mix(0.35, 1.0, force) * la;
	taille *= age < 0.0 ? 1.0 : mix(0.45, 1.0, sqrt(vieux));
	ici.y += monte_m * vieux * mix(0.6, 1.0, t.z);
	vec3 droite = normalize(cross(vec3(0.0, 1.0, 0.0), CAMERA_POSITION_WORLD - ici));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(droite, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(cross(droite, vec3(0.0, 1.0, 0.0)), 0.0), vec4(ici, 1.0));
	float miroir = fract(t.y * 13.7) < 0.5 ? -1.0 : 1.0;
	VERTEX = vec3(VERTEX.x * taille * etale * miroir, (VERTEX.y + 0.5) * taille, 0.0);
	float n = cases.x * cases.y;
	v_image = age < 0.0 ? TIME * 26.0 + t.y * n : mix(premiere, n - 1.01, vieux);
	v_force = force * (age < 0.0 ? 1.0 : 1.0 - vieux * vieux);
	// Tout contre la caméra, elles s'effacent : jamais l'écran entier.
	v_force *= smoothstep(0.8, 3.0, distance(CAMERA_POSITION_WORLD, ici));
}

vec4 image(float n, vec2 uv) {
	n = mod(floor(n), cases.x * cases.y);
	// Un cheveu en dedans : les cases voisines ne bavent pas.
	return texture(planche, (clamp(uv, 0.01, 0.99) + vec2(mod(n, cases.x), floor(n / cases.x))) / cases);
}

void fragment() {
	vec4 t = mix(image(v_image, UV), image(v_image + 1.0, UV), fract(v_image));
	float lum = max(t.r, max(t.g, t.b));
	// Le blanc des images ne reste qu'au cœur : ailleurs, c'est la couleur du feu qui parle.
	lum *= mix(1.0, lum, 0.45 * recolore);
	vec3 teinte = lum < 0.5 ? mix(sombre, milieu, lum * 2.0) : mix(milieu, clair, lum * 2.0 - 1.0);
	vec3 feu = mix(t.rgb, teinte * smoothstep(0.0, 0.15, lum), recolore);
	float a = t.a * v_force;
	ALBEDO = feu * a;
	ALPHA = a * opacite;
}
