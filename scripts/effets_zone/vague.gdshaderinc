// La taille de la vague de roche, commune à ses dalles, sa lueur, ses éclats et sa poussière.
// Au loin elle se dresse très haut ; elle s'écrase en se refermant, et passe aux pieds à la
// hauteur exacte à sauter. Elle s'abaisse aussi devant ce qu'on doit voir : le héros et le boss.

uniform float hauteur = 0.8;     // à sauter
uniform float au_loin_m = 5.5;   // ce qu'elle atteint loin du milieu
uniform vec3 boss = vec3(0.0, -1000.0, 0.0);  // sa poitrine, dans le monde ; sous le sol : aucun

// 0 aux pieds, 1 au loin.
float au_large(float du_milieu) {
	return smoothstep(1.2, 5.5, du_milieu);
}

float sommet_a(float du_milieu) {
	return mix(hauteur, max(au_loin_m, hauteur), au_large(du_milieu));
}

// Jusqu'où monter ici sans couper la vue de l'œil sur « but », large de « large ». Ce qui se
// dresse a déjà « demi » mètres de part et d'autre, plus « evase » par mètre de haut.
float sous_le_regard(vec3 ici, vec3 oeil, vec3 but, float large, float demi, float evase) {
	vec2 vers = but.xz - oeil.xz;
	float t = max(dot(ici.xz - oeil.xz, vers) / max(dot(vers, vers), 0.01), 0.0);
	float cote = length(ici.xz - oeil.xz - vers * t);
	float derriere = max(t - 1.0, 0.0) * length(vers);
	float ligne = mix(oeil.y, but.y, min(t, 1.0)) - 0.15 - ici.y + derriere * 4.0;
	return ligne + max(cote - large * min(t, 1.0) - demi - 0.2 - evase * ligne, 0.0) * 1.7 / (1.0 + 1.7 * evase);
}

// La hauteur permise à ce qui se dresse en « ici », au sol, dans le monde.
float plafond(vec3 ici, vec3 oeil, vec3 heros, float demi, float evase) {
	float permis = sous_le_regard(ici, oeil, heros + vec3(0.0, 0.35, 0.0), 0.7, demi, evase);
	if (boss.y > -900.0) {
		permis = min(permis, sous_le_regard(ici, oeil, boss, 1.0, demi, evase));
	}
	// Tout contre la caméra, encore plus bas.
	float bas = oeil.y - 1.9 - ici.y;
	permis = min(permis, bas + max(distance(ici.xz, oeil.xz) - demi - 0.4 - evase * bas, 0.0) * 0.55 / (1.0 + 0.55 * evase));
	return max(permis, hauteur);
}
