shader_type spatial;
// Nuages d'orage : sombres, déchirés en haut, avec des lueurs lentes dedans. Deux
// lectures d'une texture de bruit par couche et aucune lumière à calculer. Dessinés
// avant tout le reste de ce qui est transparent (render_priority, nuages.gd).
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec3 sombre : source_color = vec3(0.05, 0.06, 0.10);
uniform vec3 clair : source_color = vec3(0.36, 0.40, 0.52);
uniform vec3 lueur : source_color = vec3(0.62, 0.70, 1.0);
// 1 : la mer de nuages, à plat ; 0 : un rideau, tout autour.
uniform float a_plat = 0.0;
uniform float tours = 3.0;
uniform float derive = 0.004;
uniform float densite : hint_range(0.0, 1.0) = 1.0;
// Chaque lueur monte et redescend une fois par periode_s, pendant duree_s.
uniform float periode_s = 9.0;
uniform float duree_s = 2.4;

varying vec3 ici;

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	ici = VERTEX;
}

void fragment() {
	// place : dans la texture ; haut : 0 en bas du rideau, 1 en haut.
	vec2 place = mix(vec2(UV.x * tours, UV.y * 1.1), ici.xz * 0.006, a_plat);
	float haut = mix(1.0 - UV.y * 2.0, 0.3, a_plat);
	float gros = texture(bruit, place + vec2(TIME * derive, 0.0)).r;
	float fin = texture(bruit, place * 3.1 - vec2(TIME * derive * 1.7, 0.37)).r;
	float matiere = gros * 0.7 + fin * 0.3;
	float seuil = mix(0.12, 0.72, smoothstep(0.3, 1.0, haut));
	float plein = smoothstep(seuil, seuil + 0.2, matiere);
	float bord = mix(smoothstep(0.0, 0.18, haut), 1.0 - smoothstep(0.55, 1.0, length(ici.xz) / 170.0), a_plat);

	// Une lueur par grande case, chacune à son heure : jamais deux coups de suite.
	vec2 grille = mix(vec2(UV.x * 14.0, 0.0), ici.xz / 45.0, a_plat);
	vec2 case_ = floor(grille);
	float moment = fract(TIME / periode_s + hasard(case_)) * periode_s / duree_s;
	float pouls = moment < 1.0 ? sin(moment * PI) : 0.0;
	vec2 centre = fract(grille) - 0.5;
	centre.y = mix((haut - 0.4) * 1.2, centre.y, a_plat);
	float halo = max(1.0 - length(centre) * 2.0, 0.0);

	ALBEDO = mix(sombre, clair, smoothstep(0.35, 0.85, matiere) * mix(0.55, 1.0, haut))
		+ lueur * pouls * halo * halo * (0.35 + gros);
	ALPHA = plein * bord * densite;
}
