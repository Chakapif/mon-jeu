shader_type spatial;
// Un mur d'électricité : une brume sombre et déchirée, des arcs fins qui s'y tordent, et un arc
// qui crépite le long du bord exact, pour voir où il finit. Ni plaque ni cadre. Une seule
// couleur : rouge, on dashe au travers ; or, on pare ; blanc bleuté, il ne laisse passer personne.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 teinte : source_color = vec3(0.7, 0.9, 1.0);
uniform vec2 taille = vec2(4.0, 3.0); // en mètres : les filets gardent la même grosseur
uniform float voile : hint_range(0.0, 1.0) = 0.22;
uniform float force : hint_range(0.0, 1.0) = 1.0;
uniform float bord_net : hint_range(0.0, 1.0) = 1.0; // 0 : la pierre autour montre déjà où il finit

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x),
		mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Un arc : la crête d'un bruit, tordue par un autre. Il s'allume et s'éteint par places.
float arc(vec2 p, float vitesse, float fin, vec2 tord) {
	float crete = abs(bruit(p + tord + vec2(0.0, -TIME * vitesse)) - 0.5);
	float trait = fin / (crete + fin);
	return trait * trait;
}

void fragment() {
	vec2 p = UV * taille;
	vec2 au_bord = min(p, taille - p);
	float pixel = max(length(dFdx(p)), length(dFdy(p)));
	// La brume : des lambeaux qui montent, avec de vrais trous.
	vec2 tord = vec2(bruit(p * 1.7 + vec2(0.0, -TIME * 1.1)), bruit(p * 1.7 + vec2(41.0, TIME * 0.9))) - 0.5;
	float lambeaux = bruit(p * vec2(0.9, 0.35) + tord * 1.6 + vec2(TIME * 0.12, TIME * 0.5));
	float brume = voile * 1.5 * smoothstep(0.25, 0.85, lambeaux);
	// Les arcs : de grands, puis de plus fins qui partent des premiers.
	float grands = arc(p * vec2(0.55, 0.30), 0.35, max(0.012, pixel * 0.5), tord * 0.9);
	float menus = arc(p.yx * vec2(1.1, 1.5) + 17.0, 0.8, max(0.010, pixel * 0.9), tord * 1.3) * smoothstep(0.35, 0.7, lambeaux);
	float saute = 0.55 + 0.45 * step(0.35, hasard(vec2(floor(TIME * 13.0), 3.0)));
	// Le bord : le même arc, qui saute de quelques centimètres sans jamais sortir.
	bool debout = au_bord.x < au_bord.y;
	float long = debout ? p.y : p.x + 50.0;
	float ici = min(au_bord.x, au_bord.y);
	float ecart = 0.09 * bruit(vec2(long * 5.0, floor(TIME * 15.0) * 7.3)) * bord_net;
	float fin = max(0.012, pixel * 0.8);
	float bord = fin / (abs(ici - ecart) + fin);
	bord = bord * bord * bord_net;
	float feu = clamp(grands * saute + menus * 0.7 + bord, 0.0, 1.0);
	ALBEDO = mix(teinte * 0.30, mix(teinte, vec3(1.0), smoothstep(0.45, 1.0, feu)), smoothstep(0.03, 0.35, feu));
	ALPHA = clamp(brume + feu, 0.0, 1.0) * force;
}
