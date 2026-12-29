// Le rayon du néant : un cœur noir, un bord violet qui brûle, et des veines violettes qui
// courent dedans, de son arme jusqu'au bout. Un tuyau entier, posé par rayon.gdshaderinc.
// UV.x : tour du tuyau ; UV.y : long, de 0 à 1.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
#include "rayon.gdshaderinc"

uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);

varying vec3 long_vue;
varying float metres;

void vertex() {
	vec3 dehors;
	vec3 long;
	VERTEX = peau_du_rayon(UV, 1.1, dehors, long);
	NORMAL = dehors;
	metres = UV.y * distance(foyer, fin);
	long_vue = normalize((MODELVIEW_MATRIX * vec4(long, 0.0)).xyz);
}

// Un réseau de filets : là où le bruit passe par son milieu. Fin et vif, avec un halo.
float veines(vec2 p) {
	float tord = texture(bruit, p * vec2(1.0, 0.7) + 0.3).r - 0.5;
	float ecart = abs(texture(bruit, p + vec2(tord * 0.3, tord * 0.2)).r - 0.5);
	return exp(-ecart * 55.0) + 0.3 * exp(-ecart * 14.0);
}

void fragment() {
	if (UV.y > age / part_s || ouverture(UV.y) < 0.01) {
		discard;
	}
	// Vu dans sa longueur, il doit rester noir au milieu : seul le tour compte.
	vec3 regard = normalize(VIEW - long_vue * dot(VIEW, long_vue) + vec3(0.0001));
	float face = clamp(dot(NORMAL, regard), 0.0, 1.0);
	// Le bruit ronge ses côtés, et la gaine suit le bord rongé : sans cela, il serait découpé
	// comme une planche.
	float ronge = 0.65 * texture(bruit, vec2(UV.x, metres * 0.16 - TIME * 2.1)).r + 0.35 * texture(bruit, vec2(UV.x * 2.0, metres * 0.55 - TIME * 3.4)).r;
	float cote = sqrt(1.0 - face * face) / (1.0 - 0.34 * smoothstep(0.32, 0.68, ronge));
	face = sqrt(max(1.0 - cote * cote, 0.0));
	float n = texture(bruit, vec2(UV.x * 2.0 + TIME * 0.3, metres * 0.05 - TIME * 1.7)).b;
	// Deux profondeurs de veines : les plus creuses glissent quand on se déplace.
	float loin = veines(vec2(UV.x + 0.12 * face, metres * 0.045 - TIME * 0.7));
	float pres = veines(vec2(UV.x * 2.0, metres * 0.075 - TIME * 1.25));
	float bat = 0.75 + 0.25 * sin(metres * 0.9 - TIME * 14.0);
	// Le bord : une gaine de lumière, large et irrégulière, puis il se fond dans l'air.
	float large = (face - 0.3) / (0.17 + 0.1 * n);
	float gaine = exp(-large * large);
	float fondu = smoothstep(0.0, 0.2, face);
	float tete = exp(-abs(age / part_s - UV.y) * 14.0) * step(age, part_s * 1.2);  // le front qui court
	vec3 lumiere = magie * gaine * (1.0 + 0.5 * n) + mix(magie, vec3(1.0), 0.3) * pow(gaine, 6.0) * 0.35;
	lumiere += magie * (0.55 * loin + pres * bat) * mix(0.35, 1.0, smoothstep(0.35, 0.75, face));
	lumiere += magie * tete * 1.6;
	// Jamais plus clair que ce violet-là : au-delà, il virerait au rose puis au blanc.
	ALBEDO = min(lumiere, mix(magie, vec3(1.0), 0.2) * 1.1) * fondu;
	ALPHA = mix(0.97, 0.6, gaine) * fondu;
}
