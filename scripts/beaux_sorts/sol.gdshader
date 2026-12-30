// Ce qu'un sort laisse au sol, en un seul dessin : l'herbe roussie en langues
// jusqu'au bord exact de la zone, les braises, puis la marque qui s'efface.
// Le relief du bord (brins couchés, mottes) est dans souffle.gdshader.
// Le maillage suit le relief (scripts/beaux_sorts/sol.gd). UV : mètres depuis le
// centre. COLOR.a : 0 là où la zone est coupée par un mur ou n'a pas de sol.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D marque : filter_linear_mipmap, repeat_disable;
uniform vec3 couleur : source_color = vec3(1.0, 0.45, 0.1);
uniform vec3 coeur : source_color = vec3(1.0, 0.9, 0.6);
uniform float rayon = 1.0;          // bord de la zone, en mètres
uniform float rayon_marque = 1.0;
uniform float duree_onde = 0.0;     // le temps que le feu coure jusqu'au bord ; 0 : pas de zone
uniform float duree_braises = 1.5;
uniform float duree_marque = 6.0;
uniform float noirceur = 0.75;
uniform float tache = 0.0;          // roussi doux sous la marque
uniform float epaisseur = 1.0;      // moins de 1 : les traits fins se voient de loin
uniform float energie = 1.6;
uniform float graine = 0.0;         // deux explosions ne roussissent pas pareil
uniform float tord = 0.0;           // 1 : la foudre. Elle court où elle veut, jamais deux fois la même étoile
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

float alea(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float nuage(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(alea(i), alea(i + vec2(1.0, 0.0)), f.x),
			mix(alea(i + vec2(0.0, 1.0)), alea(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float d = length(UV) / rayon;
	vec3 lumiere = vec3(0.0);
	float brule = 0.0;
	if (duree_onde > 0.0) {
		float avance = clamp(age / duree_onde, 0.0, 1.0);
		float front = 1.0 - (1.0 - avance) * (1.0 - avance);
		float gros = 0.6 * nuage(UV * 2.1 + graine) + 0.4 * nuage(UV * 5.3 + graine);
		float fin = 0.6 * nuage(UV * 15.0 + graine) + 0.4 * nuage(UV * 29.0 + graine);
		// Le souffle laisse des coulées du centre vers le bord : beaucoup l'atteignent, aucune ne le dépasse.
		vec2 vers = UV / max(length(UV), 0.001);
		float coulee = 0.65 * nuage(vers * rayon * 3.2 + graine) + 0.35 * nuage(vers * rayon * 8.5 + graine);
		float bout = min(front, mix(0.62, 1.0, smoothstep(0.22, 0.58, coulee)));
		float dedans = 1.0 - smoothstep(bout - mix(0.3, max(fwidth(d), 0.03), smoothstep(0.85, 1.0, bout)), bout, d);
		// La suie, par paquets, plus dense vers le bord ; dessous, l'herbe roussie.
		float suie = smoothstep(0.42, 0.68, 0.45 * gros + 0.45 * fin + 0.22 * d);
		brule = dedans * max(clamp(mix(0.9, 0.55, d) * (0.4 + gros), 0.0, 1.0), suie);
		// Des grains de braise dans la suie seulement : sur du vert, l'orange serait jaune. Rouge
		// sombre autour, orange au cœur ; de loin, ils ne font plus qu'une lueur.
		float menu = 0.55 * nuage(UV * 19.0 + graine) + 0.45 * nuage(UV * 43.0 + graine);
		menu = mix(menu, 0.53, smoothstep(0.03, 0.1, fwidth(UV.x) + fwidth(UV.y)));
		float couve = 1.0 - smoothstep(duree_braises * 0.2, duree_braises, age);
		float braise = dedans * smoothstep(0.35, 0.9, d) * suie * smoothstep(0.48, 0.85, menu + 0.08 * couve) * couve * couve;
		lumiere = mix(couleur * vec3(0.4, 0.15, 0.1), couleur, smoothstep(0.25, 0.7, braise)) * braise;
	}
	vec2 lu = UV / rayon_marque;
	float garde = 1.0;
	float ronge = 1.0;
	if (tord > 0.0) {
		// Tournée au hasard, un côté plus long que l'autre, et les branches serpentent.
		lu = mat2(vec2(cos(graine), sin(graine)), vec2(-sin(graine), cos(graine))) * lu;
		lu += tord * 0.32 * (vec2(nuage(UV * 1.5 + graine), nuage(UV * 1.5 + graine + 37.0)) - 0.5);
		lu += tord * 0.10 * (vec2(nuage(UV * 6.0 + graine), nuage(UV * 6.0 + graine + 61.0)) - 0.5);
		lu *= mix(1.0, 0.75 + 0.5 * nuage(normalize(UV + vec2(0.0001)) * 1.4 + graine), tord);
		// L'herbe n'a pas pris partout : des branches manquent, d'autres sont coupées.
		// Photos du 30/12 : coupée plus fort, il ne restait qu'une tache. On garde la plupart des branches.
		garde = smoothstep(0.16, 0.38, nuage(UV * 2.4 + graine * 1.7) + 0.6 * (1.0 - smoothstep(0.0, 0.8, length(lu))));
		ronge = 0.7 + 0.6 * nuage(UV * 21.0 + graine);
	}
	vec4 m = texture(marque, lu * 0.5 + 0.5);
	float dans = step(max(abs(lu.x), abs(lu.y)), 1.0);
	float trace = clamp(m.r * m.a * dans * garde * ronge, 0.0, 1.0) * smoothstep(0.0, 0.12, age);
	float roussi = max(1.0 - length(mix(UV / rayon_marque, lu, tord)), 0.0);
	roussi = tache * smoothstep(0.0, 0.6, roussi) * (0.6 + 0.8 * grain(atan(UV.y, UV.x) / PI, d));
	roussi *= mix(1.0, 0.5 + 1.6 * nuage(UV * 9.0 + graine) * nuage(UV * 2.7 + graine), tord);
	float chaud = 1.0 - smoothstep(0.0, duree_braises, age);
	lumiere += mix(couleur, coeur, trace * chaud * 0.6) * trace * trace * chaud * chaud;
	float noir = max(max(pow(trace, epaisseur), min(roussi, 1.0)), min(brule, 1.0)) * noirceur * (1.0 - smoothstep(duree_marque * 0.5, duree_marque, age));
	ALBEDO = (lumiere * energie + vec3(0.012, 0.010, 0.009) * noir) * COLOR.a;
	ALPHA = noir * COLOR.a;
}
