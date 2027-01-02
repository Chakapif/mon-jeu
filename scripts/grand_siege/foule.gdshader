shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Les soldats au loin : un maillage figé, que ce shader place et fait marcher. Aucun squelette,
// aucun calcul du processeur : toute l'armée coûte quelques dessins.
// Sans éclairage de Godot : il redessinerait les 3 420 soldats à chaque passe de lumière, soit 9 ms
// sur 17 mesurées. La lune est calculée ici, par sommet : de loin, ce sont des silhouettes.

#include "armee.gdshaderinc"

uniform float clarte = 0.55;
uniform vec3 lisere : source_color = vec3(0.33, 0.44, 0.6);  // la lune, dans leur dos
uniform float hanche = 0.92;      // m
uniform vec3 ambiance = vec3(0.13, 0.21, 0.38);
uniform vec3 lune = vec3(0.35, 0.53, 0.98);
uniform vec3 lune_ou = vec3(-0.62, 0.50, -0.60);  // d'où elle éclaire

varying float dos;
varying vec3 recue;
varying float pres;
varying float colle;  // à moins de quatre mètres de l'œil, pendant la charge à cheval : il s'efface
varying float debout;  // à terre, plus de contour : il noierait tout le corps

void vertex() {
	vec2 vers;
	vec3 sol = place(INSTANCE_CUSTOM, vers);
	float hasard = INSTANCE_CUSTOM.w;
	float vit = clamp(marche + (INSTANCE_CUSTOM.z > 0.5 ? step(0.02, colonnes[int(INSTANCE_CUSTOM.z + 0.5) - 1]) * step(colonnes[int(INSTANCE_CUSTOM.z + 0.5) - 1], 0.98) : 0.0), 0.0, 1.0);
	float pas = horloge * (5.2 + hasard) + hasard * 40.0;
	vec3 p = VERTEX;
	// Les jambes : ce qui est sous la hanche tourne autour d'elle, un côté puis l'autre.
	float bas = clamp((hanche - p.y) / hanche, 0.0, 1.0);
	float cote_du_corps = p.x < 0.0 ? 1.0 : -1.0;
	p.z += sin(pas) * cote_du_corps * bas * 0.42 * vit * COLOR.a;
	p.y += max(cos(pas) * cote_du_corps, 0.0) * bas * 0.12 * vit * COLOR.a;
	p.y += abs(sin(pas)) * 0.05 * vit;
	// À l'arrêt il se balance ; en cadence il lève son arme et la rabat.
	p.x += sin(horloge * 0.9 + hasard * 60.0) * 0.03 * p.y;
	float leve = coup * (0.75 + 0.25 * fract(hasard * 17.0));
	p.y += leve * (1.0 - COLOR.a) * 0.42;
	p.y += leve * 0.05 * smoothstep(0.9, 1.5, p.y);
	float taille = 0.94 + 0.16 * fract(hasard * 53.0);
	p *= taille;
	mat2 tour = mat2(vec2(vers.y, -vers.x), vec2(vers.x, vers.y));
	p.xz = tour * p.xz;
	NORMAL.xz = tour * NORMAL.xz;
	float depuis = a_terre(sol.xz, hasard);
	NORMAL = bascule(NORMAL, chute(depuis, sol.xz, hasard));
	debout = 1.0 - smoothstep(0.0, 0.5, depuis);
	VERTEX = renverse(p, depuis, sol.xz, hasard) + sol;  // les instances sont posées à l'origine
	pres = 1.0 - smoothstep(8.0, 45.0, distance(VERTEX, CAMERA_POSITION_WORLD));
	colle = sillons > 0 ? 1.0 - smoothstep(2.2, 4.5, distance(VERTEX, CAMERA_POSITION_WORLD)) : 0.0;
	dos = hasard;
	recue = ambiance + lune * max(dot(normalize(NORMAL), normalize(lune_ou)), 0.0);
}

void fragment() {
	float bord = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
	if (colle > 0.0 && fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) < colle) {
		discard;
	}
	// On passe au milieu d'eux : des os, plus des ombres ; le ciel éclaire aussi le côté sans lune.
	float vu_de_pres = sillons > 0 ? pres * pres : 0.0;
	ALBEDO = COLOR.rgb * clarte * mix(1.0, 7.0, vu_de_pres) * (0.65 + 0.5 * dos) * (recue + ambiance * vu_de_pres) + lisere * bord * mix(0.10, 0.60, pres) * debout;
}
