// La roche brisée, telle qu'on la voit de près : son grain, en relief, posé par le côté que
// chaque face regarde. Le shader qui l'inclut déclare « bruit », et donne « face » : un tirage
// par face, pour qu'elles ne soient pas toutes du même gris.

// Où lire la roche sur une face plate. [ici_m] : le point, en mètres, dans son propre bloc.
vec2 grain_de_roche(vec3 ici_m, vec3 normale) {
	vec3 regarde = abs(normale);
	return regarde.y > max(regarde.x, regarde.z) ? ici_m.xz : (regarde.x > regarde.z ? ici_m.zy : ici_m.xy);
}

// Sa clarté (autour de 1), sa rugosité, et sa normale creusée par le grain.
void roche_vue(sampler2D image_du_grain, vec2 grain, float face, vec3 sommet, inout vec3 normale, out float clarte, out float rugueux) {
	float n = texture(image_du_grain, grain).r;
	float fin = texture(image_du_grain, grain * 3.7 + 0.2).b;
	float bosse = 0.05 * n + 0.012 * fin;
	vec3 dx = dFdx(sommet);
	vec3 dy = dFdy(sommet);
	vec3 r1 = cross(dy, normale);
	vec3 r2 = cross(normale, dx);
	float det = dot(dx, r1);
	normale = normalize(abs(det) * normale - sign(det) * (dFdx(bosse) * r1 + dFdy(bosse) * r2));
	clarte = mix(0.45, 1.7, 0.3 * face + 0.5 * n + 0.2 * fin);
	rugueux = 0.6 + 0.3 * n;
}
