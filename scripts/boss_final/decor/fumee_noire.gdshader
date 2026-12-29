shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, blend_mix, depth_draw_never, world_vertex_coords;
// La fumée noire du portail d'entrée : un ruban debout, toujours tourné vers la caméra, où
// les volutes montent. Le cœur est noir ; les bords, surtout du côté du soleil, sont
// argentés, davantage de loin : c'est ce qui la détache d'un ciel de nuit. UV.y : 0 au
// pied, 1 en haut.

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float rayon = 1.1;           // au pied, en mètres
uniform float evasement = 2.2;       // en haut, elle est tant de fois plus large
uniform float montee = 5.0;          // mètres par seconde
uniform vec3 noir : source_color = vec3(0.012, 0.010, 0.016);
uniform vec3 argent : source_color = vec3(0.42, 0.43, 0.50);
uniform vec3 vers_soleil = vec3(-0.7, 0.6, 0.3);

varying float large;        // demi-largeur du ruban, ici
varying float haut;         // mètres au-dessus du pied
varying float cote;         // de quel côté est le soleil, de -1 à 1
varying float loin;         // 0 tout près, 1 à 100 m et plus

void vertex() {
	vec3 pied = MODEL_MATRIX[3].xyz;
	haut = VERTEX.y - pied.y;
	float v = UV.y;
	large = rayon * mix(0.45, 1.0, smoothstep(0.0, 0.03, v)) * mix(1.0, evasement, v) * 1.7;
	vec3 vers = CAMERA_POSITION_WORLD - pied;
	vec3 travers = normalize(vec3(vers.z, 0.0, -vers.x) + vec3(0.0001, 0.0, 0.0));
	loin = smoothstep(15.0, 100.0, length(vers));
	cote = dot(travers, normalize(vers_soleil));
	// Le vent la fait onduler, de plus en plus en montant.
	float t = TIME * 0.12;
	vec2 vent = vec2(sin(haut * 0.021 - t * 2.1) + 0.5 * sin(haut * 0.057 - t * 4.3), cos(haut * 0.017 - t * 1.7));
	VERTEX = vec3(pied.x, VERTEX.y, pied.z) + travers * (UV.x - 0.5) * 2.0 * large + vec3(vent.x, 0.0, vent.y) * rayon * 5.0 * v;
}

void fragment() {
	float x = (UV.x - 0.5) * 2.0;
	float m = haut - TIME * montee;
	// Les volutes, plus serrées sur les côtés comme sur une vraie colonne ronde.
	float rond = asin(clamp(x, -1.0, 1.0)) * large;
	vec2 grandes = vec2(rond * 0.055 + haut * 0.004, m * 0.030);
	vec2 petites = vec2(rond * 0.14 - haut * 0.006, m * 0.075 + 0.4);
	float a = texture(bruit, grandes).b;
	float b = texture(bruit, petites).b;
	float volutes = a * 0.62 + b * 0.38;
	float bord = 1.0 - abs(x);
	float dense = smoothstep(0.10, 0.62, bord * 1.15 + (volutes - 0.5) * 1.5 - 0.12);
	// La lumière : la volute d'à côté, vers le soleil, fait-elle de l'ombre ?
	float pas = 0.05 * sign(cote);
	float b_soleil = texture(bruit, petites + vec2(pas, 0.02)).b * 0.38 + texture(bruit, grandes + vec2(pas * 0.6, 0.012)).b * 0.62;
	float relief = clamp(0.5 + (volutes - b_soleil) * 3.0, 0.0, 1.0);
	float flanc = smoothstep(0.15, 0.75, abs(x)) * (0.55 + 0.45 * sign(x) * cote);
	float clair = relief * (0.04 + 0.26 * flanc) + flanc * loin * (0.35 + 0.5 * volutes);
	// Au pied, la lumière du portail la prend par-dessous.
	clair += relief * 0.35 * exp(-haut * 0.10);
	ALBEDO = mix(noir, argent, clamp(clair, 0.0, 1.0));
	ALPHA = dense * 0.97 * (1.0 - smoothstep(0.55, 1.0, UV.y)) * smoothstep(0.0, 0.004, UV.y);
}
