// Le sol cède là où un coup va tomber : la terre noircit et se fend depuis le milieu, et
// un liseré lumineux, au bord exact de ce qui touche, dit s'il faut parer ou s'écarter.
// Posé par effets_heros.gd sur le disque d'effets_danger.gd, qui suit le relief.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 centre;            // dans le monde
uniform float rayon = 1.3;
uniform float avance = 0.0;     // 0 : le geste commence ; 1 : le coup tombe
uniform float epais_m = 0.1;     // du liseré
uniform float eclaire_m = 0.5;   // jusqu'où il éclaire la terre, vers le dedans
uniform vec3 couleur : source_color = vec3(0.6, 0.48, 0.22);
uniform vec3 coeur : source_color = vec3(1.0, 0.9, 0.7);
uniform vec3 terre : source_color = vec3(0.05, 0.04, 0.03);

varying vec2 ici;  // mètres depuis le milieu

void vertex() {
	ici = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - centre.xz;
}

void fragment() {
	float loin = length(ici);
	float r = loin / rayon;
	float gros = texture(bruit, ici * 0.17).r;
	float fin = texture(bruit, ici * 0.61 + 0.37).r;
	float pris = 1.0 - smoothstep(avance * 1.35 - 0.4, avance * 1.35, r + (gros - 0.5) * 0.4);
	float remue = pris * mix(0.2, 0.5, avance) * (0.7 + 0.3 * smoothstep(0.35, 0.7, fin));
	remue *= 1.0 - 0.5 * smoothstep(0.7, 1.0, r);  // rien de net au bord, que le liseré
	// Les fentes suivent les crêtes du bruit et s'ouvrent peu à peu.
	float crete = abs(texture(bruit, ici * 0.18 + vec2(0.71, 0.13)).r - 0.5);
	float ouverture = mix(0.005, 0.028, avance) * (1.3 - r);
	float fente = (1.0 - smoothstep(ouverture, ouverture * 2.0 + 0.003, crete)) * pris;
	// Le liseré : clair au cœur, il s'use par endroits comme un trait dans la terre.
	float bord = rayon - loin - fin * 0.03;
	float dedans = smoothstep(0.0, 0.012, bord);
	float lisere = dedans * (1.0 - smoothstep(epais_m * 0.7, epais_m, bord)) * (0.85 + 0.15 * smoothstep(0.3, 0.6, gros));
	float clair = smoothstep(0.65, 0.15, abs(bord / epais_m - 0.45)) * (0.7 + 0.3 * sin(TIME * 5.5 + atan(ici.y, ici.x) * 2.0));
	vec3 trait = mix(couleur, coeur, max(clair, 0.6 * smoothstep(0.75, 1.0, avance)));
	// Une ombre le détache de l'herbe comme du sable ; sa lumière accroche la terre, et bat
	// vers le milieu.
	float d = max(bord, 0.0);
	float ombre = 0.85 * dedans * exp(-d / (eclaire_m * 0.55));
	float onde = pow(0.5 + 0.5 * sin(d * 5.0 - TIME * 5.5), 3.0);
	float halo = exp(-d / (eclaire_m * 0.42)) * (0.5 + 0.5 * avance) + 0.4 * onde * exp(-d / eclaire_m);
	vec3 sol = terre * (1.0 - 0.8 * fente) + couleur * halo * dedans * (0.15 + 0.7 * fin);
	ALBEDO = mix(sol, trait, lisere);
	ALPHA = clamp(max(max(max(remue, fente * 0.9), ombre), lisere), 0.0, 1.0);
}
