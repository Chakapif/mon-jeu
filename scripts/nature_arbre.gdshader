shader_type spatial;
// Arbres de nature.gd : écorces et branches dans une seule image, vent, et effacement de ce qui
// est entre la caméra et le héros. Couleur des points : r ombre, g souplesse, b hasard.
// En forêt, des dizaines de branches se couvrent les unes les autres : tout ce qui peut se
// calculer par point l'est (lumière comprise) ; par pixel, il reste une lecture d'image et la coupe.
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, vertex_lighting;
uniform sampler2D image : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 teinte = vec3(1.0);
uniform float saturation = 1.0;
uniform float vent = 0.10;
uniform float lumiere = 1.0;
uniform float ecorce = 0.5;
uniform float lueur = 0.0; // part de la couleur gardée à l'ombre
uniform float douceur = 2.5; // retient les branches en plein soleil, sans les aplatir
uniform float densite = 150.0; // points de l'image pour un mètre d'arbre
// Les noms et le calcul du « fondu selon la distance » des matières de Godot : fondu_arbres.gd les règle.
uniform float distance_fade_min_distance = 0.0;
uniform float distance_fade_max_distance = 0.001;
varying vec3 ton;
varying float coupe;
varying float fondu;
void vertex() {
	float hasard = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.99, 78.23))) * 43758.5);
	float t = TIME * (1.1 + hasard * 0.5) + hasard * 40.0 + VERTEX.y;
	VERTEX.xz += vec2(sin(t), cos(t * 0.83)) * COLOR.g * vent;
	VERTEX.y += sin(t * 1.7 + COLOR.b * 6.0) * COLOR.g * vent * 0.6;
	float loin = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	fondu = smoothstep(distance_fade_min_distance, distance_fade_max_distance, loin);
	// Au loin l'image rétrécit et les branches maigrissent : la coupe se relâche d'autant.
	float reduction = log2(densite * loin * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y));
	coupe = 0.42 / (1.0 + clamp(reduction, 0.0, 5.0) * 0.28);
	float feuille = step(0.02, COLOR.g);
	ton = teinte * lumiere * mix(0.82, 1.18, hasard) * mix(ecorce, 1.0, smoothstep(0.0, 0.04, COLOR.g))
			* mix(0.35, 1.0, COLOR.r) * mix(1.0, 1.15, feuille);
}
void fragment() {
	if (fondu < 0.999 && (fondu < 0.001 || fondu < fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))))) { discard; }
	vec4 c = texture(image, UV, -0.8); // un peu plus net que ce que Godot choisirait
	if (c.a < coupe) { discard; }
	ALBEDO = mix(vec3(dot(c.rgb, vec3(0.3, 0.59, 0.11))), c.rgb, saturation) * ton;
	ALBEDO /= 1.0 + douceur * dot(ALBEDO, vec3(0.3, 0.59, 0.11));
	EMISSION = ALBEDO * lueur;
	ROUGHNESS = 1.0;
}
