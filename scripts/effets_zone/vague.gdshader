// La vague de roche : des bouts de dalle (roche.gd, dalle()) rangés dans le sol, qui se
// dressent quand elle passe, basculent les uns contre les autres et se brisent en retombant.
// INSTANCE_CUSTOM.xy : sa case, dans un carreau de « cote » cases
// qui se répète : chaque dalle reste à sa place quand le milieu bouge.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx, shadows_disabled, fog_disabled;

#include "vague.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 roche : source_color = vec3(0.055, 0.05, 0.075);
uniform vec3 dessus : source_color = vec3(0.17, 0.16, 0.155);  // le sol, tel qu'il était
uniform vec3 magie : source_color = vec3(0.7, 0.42, 1.0);
uniform vec3 lisere : source_color = vec3(0.85, 0.34, 0.11);
uniform vec3 lisere_vif : source_color = vec3(1.0, 0.54, 0.24);
uniform vec2 centre;             // où elle se referme, dans le repère du sol
uniform float cote = 37.0;
uniform float pas = 0.6;         // d'une case à l'autre, en mètres
uniform float rayon = 5.0;
uniform float epaisseur = 0.4;   // elle blesse de part et d'autre du rayon
uniform float force = 1.0;
uniform float age = -1.0;        // secondes depuis le coup
uniform float reste_s = 0.8;

varying float leve;
varying float haut;     // part de la hauteur de la vague ici
varying float arete;    // mètres depuis l'arête du dessus de la dalle
varying float dehors;   // 1 : le côté qui se dresse, là où cette arête est la crête
varying float brise;
varying float gras;     // le fil de braise s'épaissit avec les dalles
varying vec2 grain;
varying float face;
varying float au_jour;  // 1 : la face qui était le sol
varying vec3 partout;  // dans le repère du sol : ce qui se lit d'une dalle à l'autre

vec2 hasard(vec2 c) {
	return fract(sin(vec2(dot(c, vec2(127.1, 311.7)), dot(c, vec2(269.5, 183.3)))) * 43758.5453);
}

vec2 tourner(vec2 v, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

void vertex() {
	vec2 numero = INSTANCE_CUSTOM.xy + cote * floor((centre / pas - INSTANCE_CUSTOM.xy) / cote + 0.5);
	vec2 h = hasard(numero);
	vec2 g = hasard(numero + 57.3);
	vec2 e = hasard(numero * 1.7 + 11.9);
	vec2 ici = (numero + 0.5 + (h - 0.5) * 0.9) * pas - centre;
	float d = length(ici);
	vec2 vers = d > 0.001 ? -ici / d : vec2(1.0, 0.0);
	float loin = au_large(d);
	float sommet = sommet_a(d);

	// Quelques dalles énormes, d'autres petites ; aux pieds, toutes à la hauteur à sauter.
	float grand = mix(mix(0.85, 1.06, h.y), mix(0.28, 1.12, pow(h.y, 0.7)), loin);
	float etale = mix(mix(1.35, 1.9, e.x), mix(0.65, 1.15, e.x), loin);
	// Plus elles sont grandes, plus elles sont rares.
	float la = step(g.x, pow(min(1.9 * pas / (sommet * grand), 1.0), 1.6));
	vec3 monde = (MODEL_MATRIX * vec4(ici.x, 0.0, ici.y, 1.0)).xyz;
	sommet = min(sommet, plafond(monde, CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz, 0.0, 0.45 * grand * etale));
	float taille = sommet * grand;

	// Un séisme n'est pas un cercle : la crête ondule, et chacune part à son heure.
	float angle = atan(ici.y, ici.x);
	float houle = sin(angle * 5.0 + 1.3) * 0.5 + sin(angle * 11.0 + 4.0) * 0.3 + sin(angle * 2.0) * 0.2;
	float s = d - rayon + (h.x - 0.5) * 0.35 + ((g.y - 0.5) * 0.9 + houle * 0.45) * loin;
	// Devant elle, le sol se soulève déjà et tremble. Puis elles se dressent d'un coup.
	float tremble = 0.75 + 0.25 * sin(TIME * mix(31.0, 47.0, e.y) + h.y * 50.0);
	float avant = 0.2 * smoothstep(-2.8, -0.7, s) * tremble * smoothstep(0.3, 1.4, d) * step(0.35, h.y);
	leve = max(avant, smoothstep(mix(-0.35, -0.7, g.y), 0.0, s));
	leve *= 1.0 - smoothstep(epaisseur * 0.7, epaisseur + mix(0.8, 1.7, loin) + 0.45 * taille, s);
	leve *= force * (1.0 - smoothstep(0.1, 0.9, max(age, 0.0) / reste_s));
	brise = max(smoothstep(0.1, 0.7 + 0.25 * taille, s), smoothstep(0.0, 0.35, age / reste_s));
	taille *= la * step(0.001, leve);  // au repos, rien : le sol est là

	// Chaque morceau de la dalle s'écarte et roule sur lui-même quand elle se brise.
	vec3 noyau = CUSTOM0.xyz;
	vec2 sien = hasard(noyau.xz * 9.0 + numero);
	vec3 p = VERTEX - noyau;
	vec3 n = NORMAL;
	au_jour = step(0.5, n.y);
	grain = (au_jour > 0.5 || n.y < -0.5 ? p.xz : vec2(p.x + p.z, p.y)) * taille * 0.55 + h * 7.0;
	float roule = (sien.x - 0.5) * 2.6 * brise;
	float vrille = (sien.y - 0.5) * 2.0 * brise;
	p.xy = tourner(p.xy, roule);
	n.xy = tourner(n.xy, roule);
	p.yz = tourner(p.yz, vrille);
	n.yz = tourner(n.yz, vrille);
	p += noyau * (1.0 + vec3(1.1, 0.0, 1.1) * brise);
	p.xz = tourner(p.xz, h.x * TAU);
	n.xz = tourner(n.xz, h.x * TAU);
	p *= taille;

	// La charnière est au pied, côté milieu : le bord de dehors monte, et déferle par-dessus.
	vers = tourner(vers, (e.y - 0.5) * mix(0.5, 1.5, loin));
	vec2 travers = vec2(-vers.y, vers.x);
	float bascule = leve * mix(mix(0.95, 0.6, loin), mix(1.75, 2.0, loin), fract(h.x * 7.3)) + 0.05 * leve * sin(TIME * 30.0 + h.y * 50.0);
	float gond = 0.46 * taille;
	vec2 debout = tourner(vec2(dot(p.xz, vers) - gond, p.y), -bascule);
	debout.x += gond;
	float w = dot(p.xz, travers) * etale;
	arete = UV.x * taille;
	dehors = smoothstep(0.02, 0.2, -dot(p.xz, vers) / max(taille, 0.01));
	// Et elles penchent de côté, les unes contre les autres.
	float penche = (fract(g.y * 13.7) - 0.5) * 1.2 * loin * leve;
	vec2 cote_a_cote = tourner(vec2(w, debout.y), penche);
	debout.y = min(cote_a_cote.y - 0.3 * (1.0 - smoothstep(0.0, 0.1, leve)), sommet);
	vec2 plat = ici + vers * debout.x + travers * cote_a_cote.x;
	VERTEX = vec3(plat.x, debout.y, plat.y);

	vec2 nd = tourner(vec2(dot(n.xz, vers), n.y), -bascule);
	vec2 nt = tourner(vec2(dot(n.xz, travers) / etale, nd.y), penche);
	vec2 np = vers * nd.x + travers * nt.x;
	NORMAL = normalize(vec3(np.x, nt.y, np.y));
	haut = debout.y / sommet;
	gras = mix(1.0, 1.9, loin);
	partout = VERTEX + vec3(centre.x, 0.0, centre.y);
	face = CUSTOM0.w;
}

void fragment() {
	// Le grain de la roche, en relief : sans lui, les grandes dalles seraient lisses.
	float n = texture(bruit, grain).r;
	float fin = texture(bruit, grain * 3.7 + 0.2).b;
	float bosse = 0.07 * n + 0.012 * fin;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	NORMAL = normalize(abs(det) * NORMAL - sign(det) * (dFdx(bosse) * r1 + dFdy(bosse) * r2));
	ALBEDO = mix(roche, dessus, 0.75 * au_jour) * mix(0.45, 1.7, 0.3 * face + 0.5 * n + 0.2 * fin);
	ROUGHNESS = 0.6 + 0.3 * n;
	SPECULAR = 0.3;
	// Le vide au creux de la vague : il monte du pied, court dans la roche, et sort des cassures.
	float veine = exp(-abs(texture(bruit, grain * 0.7 + 0.3).r - 0.5) * 70.0);
	float pied = exp(-max(haut, 0.0) * 9.0);
	vec3 vide = magie * (0.9 * pied * (0.2 + n) + (0.45 + 1.3 * brise) * veine * (1.0 - 0.6 * haut) * (1.0 - 0.7 * au_jour)) * leve;
	// La crête, à la hauteur exacte à sauter : un fil de braise déchiré, sur l'arête des dalles dressées.
	float dechire = mix(texture(bruit, partout.xz * 0.35 + partout.y * 0.2).b, texture(bruit, partout.xz * 0.9 + partout.y * 0.7).b, 0.35);
	float pixel = max(fwidth(arete), 0.0005);
	float trait = max(mix(0.004, 0.028, smoothstep(0.42, 0.75, dechire)) * gras, pixel * 0.7);
	float crete = (1.0 - smoothstep(trait, trait + pixel, arete)) * smoothstep(0.3, 0.42, dechire);
	crete *= dehors * smoothstep(0.5, 0.75, haut) * smoothstep(0.6, 0.9, leve) * (1.0 - smoothstep(0.2, 0.7, brise));
	EMISSION = mix(vide, mix(lisere, lisere_vif, smoothstep(0.45, 0.8, dechire)) * (0.7 + 0.5 * dechire), crete);
	ALBEDO *= 1.0 - crete;
}
