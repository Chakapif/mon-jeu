shader_type spatial;
// Un mur d'électricité : une brume sombre et déchirée, des arcs fins qui s'y tordent, et un arc
// qui crépite le long du bord exact, pour voir où il finit. Ni plaque ni cadre. Une seule
// couleur : rouge, on dashe au travers ; or, on pare ; blanc bleuté, il ne laisse passer personne.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 teinte : source_color = vec3(0.7, 0.9, 1.0);
uniform vec2 taille = vec2(4.0, 3.0); // en mètres : les filets gardent la même grosseur
uniform float voile : hint_range(0.0, 1.0) = 0.22;
uniform float force : hint_range(0.0, 1.0) = 1.0;
const int ECLAIRS = 4;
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

// Une ligne brisée : des segments droits entre des points au hasard, donc des angles vifs.
float brisee(float x, float graine) {
	float i = floor(x);
	return mix(hasard(vec2(i, graine)), hasard(vec2(i + 1.0, graine)), x - i) - 0.5;
}

// La hauteur d'un éclair à l'abscisse x : de grands coudes, puis de plus en plus petits.
float eclair(float x, float graine) {
	return brisee(x * 0.9, graine) + 0.45 * brisee(x * 2.3, graine + 7.0)
		+ 0.22 * brisee(x * 5.9, graine + 13.0) + 0.10 * brisee(x * 14.0, graine + 19.0);
}

// À quelle distance du trait on est, sans que les pentes raides ne le grossissent.
float loin(float y, float x, float graine, float ampleur) {
	float ici = eclair(x, graine) * ampleur;
	float pente = (eclair(x + 0.02, graine) * ampleur - ici) / 0.02;
	return abs(y - ici) / sqrt(1.0 + pente * pente);
}

float trait(float d, float fin) {
	float t = fin / (d + fin);
	return t * t;
}

void fragment() {
	vec2 p = UV * taille;
	vec2 au_bord = min(p, taille - p);
	float pixel = max(length(dFdx(p)), length(dFdy(p)));
	// Les éclairs sautent d'un montant à l'autre, dans le sens le plus long.
	vec2 q = taille.x >= taille.y ? p : p.yx;
	float haut = min(taille.x, taille.y);
	// La brume : des lambeaux qui montent, avec de vrais trous, et rien de plat.
	vec2 tord = vec2(bruit(p * 1.7 + vec2(0.0, -TIME * 1.1)), bruit(p * 1.7 + vec2(41.0, TIME * 0.9))) - 0.5;
	float lambeaux = 0.65 * bruit(p * vec2(0.9, 0.45) + tord * 1.6 + vec2(TIME * 0.12, TIME * 0.5))
		+ 0.35 * bruit(p * vec2(2.6, 1.4) + tord * 2.0 + vec2(-TIME * 0.2, TIME * 0.9));
	float brume = voile * 1.6 * smoothstep(0.38, 0.8, lambeaux);
	float feu = 0.0;
	float lueur = 0.0;
	for (int i = 0; i < ECLAIRS; i++) {
		float k = float(i);
		// Chacun a son rythme : il claque, pâlit, puis repart ailleurs.
		float age = TIME * (3.1 + 1.3 * hasard(vec2(k, 1.0))) + k * 0.37;
		float graine = floor(age) * 3.7 + k * 31.0;
		float vif = 1.0 - 0.75 * smoothstep(0.1, 1.0, fract(age));
		float place = haut * (k + 0.2 + 0.6 * hasard(vec2(graine, 5.0))) / float(ECLAIRS);
		float d = loin(q.y - place, q.x, graine, haut * 0.42);
		float fin = max(0.010, pixel * 0.6);
		feu += trait(d, fin) * vif;
		lueur += exp(-d * 7.0) * vif;
		// Une branche en part de biais et se perd.
		float ou = (taille.x >= taille.y ? taille.x : taille.y) * hasard(vec2(graine, 9.0));
		float sens = hasard(vec2(graine, 11.0)) < 0.5 ? -1.0 : 1.0;
		float suite = (q.x - ou) * sens;
		float base = place + eclair(ou, graine) * haut * 0.42 + suite * (hasard(vec2(graine, 15.0)) - 0.5) * 1.8;
		float bout = 1.0 - smoothstep(0.0, haut * 0.6, suite);
		feu += trait(loin(q.y - base, q.x, graine + 50.0, haut * 0.16), fin * 0.7) * vif * bout * step(0.0, suite) * 0.8;
	}
	// Le bord : le même arc, qui saute de quelques centimètres sans jamais sortir.
	bool debout = au_bord.x < au_bord.y;
	float long = debout ? p.y : p.x + 50.0;
	float ecart = 0.09 * (brisee(long * 5.0, floor(TIME * 15.0) * 7.3) + 0.5) * bord_net;
	feu += trait(abs(min(au_bord.x, au_bord.y) - ecart), max(0.012, pixel * 0.8)) * bord_net;
	feu = clamp(feu, 0.0, 1.0);
	lueur = clamp(lueur, 0.0, 1.0);
	// La lueur éclaire la brume là où elle est ; entre les lambeaux, on voit au travers.
	ALBEDO = mix(teinte * (0.30 + 0.55 * lueur), mix(teinte, vec3(1.0), smoothstep(0.35, 0.9, feu)), smoothstep(0.03, 0.35, feu));
	ALPHA = clamp(brume * (0.7 + 0.8 * lueur) + 0.16 * lueur + feu, 0.0, 1.0) * force;
}
