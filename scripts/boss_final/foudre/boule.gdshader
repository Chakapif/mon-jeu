// La boule de foudre à parer : un cœur blanc et petit, des arcs d'or qui en partent dans tous
// les sens et claquent jusqu'au rayon qui touche. Ni sphère lisse ni disque. Un carré face à la
// caméra, à la taille du nœud.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(0.95, 0.81, 0.56);
uniform float rayon = 0.9;      // ce qui touche, en mètres
const float LARGE = 1.45;       // rayon du carré, en rayons de la boule

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX = vec3((UV * 2.0 - 1.0) * vec2(1.0, -1.0) * rayon * LARGE * length(MODEL_MATRIX[0].xyz), 0.0);
}

// Des arcs qui partent du cœur : la crête d'un bruit serré autour, étiré vers le dehors.
float arcs(float tour, float r, float combien, float saut, float fin) {
	float tord = (textureLod(bruit, vec2(tour * 2.0 + saut, r * 0.55), 0.5).b - 0.5) * 0.05 * r;
	float ecart = abs(textureLod(bruit, vec2((tour + tord) * combien, r * 0.07 + saut), 0.0).r - 0.5);
	float trait = fin / (ecart + fin);
	return trait * trait;
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * LARGE;
	float r = length(p);
	float tour = atan(p.y, p.x) / TAU + 0.5;
	// Deux dessins qui se relaient en fondu : ça claque sans clignoter.
	float temps = TIME * 9.0;
	float relais = smoothstep(0.0, 1.0, fract(temps));
	float saut_a = fract(sin(floor(temps) * 91.7) * 437.6);
	float saut_b = fract(sin((floor(temps) + 1.0) * 91.7) * 437.6);
	float fil = mix(arcs(tour, r, 2.0, saut_a, 0.012), arcs(tour, r, 2.0, saut_b, 0.012), relais);
	fil += 0.5 * mix(arcs(tour, r, 4.0, saut_b, 0.008), arcs(tour, r, 4.0, saut_a, 0.008), relais);
	float bout = 0.86 + 0.24 * textureLod(bruit, vec2(tour * 3.0, TIME * 0.5), 0.5).b;
	fil *= (1.0 - smoothstep(bout - 0.18, bout, r)) * smoothstep(0.05, 0.2, r);
	// Le bord : quelques morceaux d'arc qui en font le tour, là où elle touche.
	float autour = textureLod(bruit, vec2(tour * 2.0 + TIME * 0.21, 0.4), 0.5).r;
	float bord = exp(-abs(r - 0.96 - 0.10 * (textureLod(bruit, vec2(tour * 5.0, TIME * 0.9), 0.5).r - 0.5)) * 30.0) * smoothstep(0.46, 0.62, autour);
	float coeur = exp(-r * r * 26.0) * 1.6;
	float halo = 0.35 * exp(-r * 2.6) * (1.0 - smoothstep(LARGE * 0.7, LARGE, r));
	float feu = clamp(fil + 0.8 * bord + coeur, 0.0, 1.6);
	ALBEDO = mix(teinte, vec3(1.0, 0.98, 0.92), clamp(coeur + fil * 0.5 - 0.2, 0.0, 1.0)) * feu + teinte * halo;
	// L'air s'assombrit autour : l'or se lit aussi devant un ciel clair.
	ALPHA = clamp(0.5 * exp(-r * r * 1.7) * (1.0 - smoothstep(1.0, LARGE, r)) + 0.5 * feu, 0.0, 0.95);
}
