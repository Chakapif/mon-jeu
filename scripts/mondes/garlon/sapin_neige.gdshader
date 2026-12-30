shader_type spatial;
// Un sapin sous la neige : les arbres de la lande (assets/nature), la neige posée sur le dessus des
// branches. « charge » : 1, il plie sous elle ; 0, il l'a laissée tomber. Couleur des points : r ombre,
// g souplesse, b hasard. Donnée de chaque arbre du décor : r sa charge, g sa clarté.
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, vertex_lighting;
uniform sampler2D image : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D bruit : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte = vec3(0.86, 0.95, 0.98);
uniform vec3 neige_teinte : source_color = vec3(0.76, 0.81, 0.89);
uniform float charge = 1.0;
uniform float secoue = 0.0;     // m : il tremble
uniform float lumiere = 1.15;
uniform float vent = 0.06;
uniform float densite = 150.0;  // points de l'image pour un mètre d'arbre
uniform float fondu = 0.14;     // large : la neige s'étale sans tache nette, pour les panneaux du lointain
uniform float efface_de = 0.6;  // m de la caméra : les branches devant l'objectif disparaissent
uniform float efface_a = 2.4;
varying vec3 p;
varying float haut;
varying float ton;
varying float tenue;
varying float loin;
varying float coupe;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 1.2 + p.x * 0.7 + p.y;
	VERTEX.xz += vec2(sin(t), cos(t * 0.83)) * COLOR.g * vent;
	VERTEX.xz += vec2(sin(TIME * 41.0), cos(TIME * 37.0)) * COLOR.g * secoue;
	tenue = charge * (INSTANCE_CUSTOM.r > 0.0 ? INSTANCE_CUSTOM.r : 1.0);
	VERTEX.y -= COLOR.g * tenue * 0.22;
	haut = normalize(mat3(MODEL_MATRIX) * NORMAL).y * 0.5 + 0.5;
	ton = lumiere * mix(0.35, 1.0, COLOR.r) * (INSTANCE_CUSTOM.g > 0.0 ? INSTANCE_CUSTOM.g : 1.0);
	loin = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	// Au loin l'image rétrécit et les branches maigrissent : la coupe se relâche (nature_arbre.gdshader).
	float reduction = log2(densite * loin * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y));
	coupe = 0.42 / (1.0 + clamp(reduction, 0.0, 5.0) * 0.28);
}

void fragment() {
	vec4 c = texture(image, UV);
	float net = smoothstep(efface_de, efface_a, loin);
	float trame = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	// La neige bouche les trous entre les aiguilles : la coupe se relâche sous elle.
	float n = texture(bruit, p.xz * 0.8 + p.y * vec2(0.37, 0.9)).r;
	// Pleine charge : le dessus des branches est blanc, le dessous et le tronc restent sombres.
	float blanc = smoothstep(1.09 - tenue * 0.36 - fondu * 0.5, 1.09 - tenue * 0.36 + fondu * 0.5, n * 0.75 + haut * 0.6);
	if (c.a < coupe * mix(1.0, 0.6, blanc) || net < trame) { discard; }
	vec3 vert = mix(vec3(dot(c.rgb, vec3(0.3, 0.59, 0.11))), c.rgb, 0.6) * teinte;
	// Les aiguilles se devinent sous la neige : sans elles, l'arbre a l'air découpé dans du papier.
	float dessin = mix(0.62, 1.12, smoothstep(0.02, 0.30, dot(c.rgb, vec3(0.333)))) * mix(0.82, 1.08, n);
	ALBEDO = mix(vert * ton, neige_teinte * dessin * mix(0.5, 1.0, clamp(ton * 0.8, 0.0, 1.0)), blanc);
	EMISSION = ALBEDO * 0.03;
	ROUGHNESS = 1.0;
}
