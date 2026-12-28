// Tout ce qu'un sort laisse au sol, en un seul dessin : l'onde qui court
// jusqu'au bord exact de la zone, les braises, puis la marque qui s'efface.
// Le maillage suit le relief (scripts/beaux_sorts/sol.gd). UV : mètres depuis le
// centre. COLOR.a : 0 là où la zone est coupée par un mur ou n'a pas de sol.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D marque : filter_linear_mipmap, repeat_disable;
uniform vec3 couleur : source_color = vec3(1.0, 0.45, 0.1);
uniform vec3 coeur : source_color = vec3(1.0, 0.9, 0.6);
uniform float rayon = 1.0;          // bord de la zone, en mètres
uniform float rayon_marque = 1.0;
uniform float duree_onde = 0.0;     // 0 : pas d'onde (sort sans zone)
uniform float duree_anneau = 1.0;   // le bord reste visible ce temps-là
uniform float duree_braises = 1.5;
uniform float duree_marque = 6.0;
uniform float noirceur = 0.75;
uniform float tache = 0.0;          // roussi doux sous la marque
uniform float epaisseur = 1.0;      // moins de 1 : les traits fins se voient de loin
uniform float energie = 1.6;
uniform float age = 0.0;

void vertex() {
	// Rapproché de la caméra le long du regard : l'image ne bouge pas, et les
	// bosses du terrain ne passent plus au travers.
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.985;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

// Grain irrégulier qui tourne avec l'angle : le bord est du feu, pas un trait.
float grain(float angle, float d) {
	vec2 p = vec2(angle * 1.9 + d * 0.7, d * 1.3 - age * 0.35);
	return texture(marque, 0.3 + 0.4 * abs(fract(p) * 2.0 - 1.0)).r;
}

void fragment() {
	float d = length(UV) / rayon;
	vec3 lumiere = vec3(0.0);
	if (duree_onde > 0.0) {
		float avance = clamp(age / duree_onde, 0.0, 1.0);
		float front = 1.0 - (1.0 - avance) * (1.0 - avance);
		float reste = 1.0 - smoothstep(duree_onde, duree_onde + duree_anneau, age);
		float fin = max(fwidth(d), 0.004);
		float dedans = 1.0 - smoothstep(front - fin, front, d);
		float bord = smoothstep(front - 0.05, front - 0.015, d) * dedans;
		float voile = smoothstep(front - mix(0.55, 0.22, avance), front, d) * dedans;
		float feu = 0.55 + 0.9 * grain(atan(UV.y, UV.x) / PI, d);
		lumiere = (mix(couleur, coeur, 0.55) * bord * mix(1.0, feu, 0.6)
				+ couleur * voile * voile * 0.6 * feu) * reste * reste;
	}
	vec4 m = texture(marque, UV / rayon_marque * 0.5 + 0.5);
	float dans = step(max(abs(UV.x), abs(UV.y)), rayon_marque);
	float trace = m.r * m.a * dans * smoothstep(0.0, 0.12, age);
	float roussi = max(1.0 - length(UV) / rayon_marque, 0.0);
	roussi = tache * smoothstep(0.0, 0.6, roussi) * (0.6 + 0.8 * grain(atan(UV.y, UV.x) / PI, d));
	float chaud = 1.0 - smoothstep(0.0, duree_braises, age);
	lumiere += mix(couleur, coeur, trace * chaud * 0.6) * trace * trace * chaud * chaud;
	float noir = max(pow(trace, epaisseur), min(roussi, 1.0)) * noirceur * (1.0 - smoothstep(duree_marque * 0.5, duree_marque, age));
	ALBEDO = (lumiere * energie + vec3(0.012, 0.010, 0.009) * noir) * COLOR.a;
	ALPHA = noir * COLOR.a;
}
