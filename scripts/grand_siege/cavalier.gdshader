shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Un cavalier et son cheval, sans squelette : l'image « gestes » donne la place de chaque point à chaque
// instant (outils/grand_siege/cavalier.py). UV2 : la case de ce point ; charge.gd dit quel instant.
//
// INSTANCE_CUSTOM : x, y = les deux images entre lesquelles il est, z = la part de la seconde,
// w = la lance, de 0 (couchée, pour charger) à 1 (dressée). L'alpha de la couleur dit ce qu'est chaque
// point : 1 le cheval, 0,8 le cavalier et l'acier, 0,65 la housse, 0,5 la cape, moins la lance.

uniform sampler2D gestes : filter_nearest, repeat_disable;
uniform int lignes = 1;           // lignes de l'image pour un instant
uniform ivec2 la_main = ivec2(0); // la case de la main : la lance tourne autour d'elle
uniform float horloge = 0.0;
uniform float vent = 0.0;         // 0 : arrêté, 1 : au galop
uniform vec3 robe = vec3(0.0);    // noire : une des quatre robes de la troupe ; sinon, celle-ci
uniform vec3 couleur_housse = vec3(0.0);  // de même
uniform float usure = 0.0;        // 1 : poil inégal et mouillé, boue, étoffe usée au bord foncé (vus de près)

varying vec3 teinte;
varying float acier;
varying vec3 repos;               // sa place au repos, pour que l'usure reste collée à lui
varying float bord;               // étoffe : 0 tenue, 1 le bas

float alea(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float bruit(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(alea(i), alea(i + vec3(1, 0, 0)), f.x), mix(alea(i + vec3(0, 1, 0)), alea(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(alea(i + vec3(0, 0, 1)), alea(i + vec3(1, 0, 1)), f.x), mix(alea(i + vec3(0, 1, 1)), alea(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

vec3 lire(ivec2 ou, int image, int quoi) {
	return texelFetch(gestes, ivec2(ou.x, ou.y + (image * 2 + quoi) * lignes), 0).rgb;
}

void vertex() {
	ivec2 ou = ivec2(int(UV2.x * 1024.0), int(UV2.y * float(lignes)));
	int a = int(INSTANCE_CUSTOM.x + 0.5);
	int b = int(INSTANCE_CUSTOM.y + 0.5);
	float m = INSTANCE_CUSTOM.z;
	vec3 p = mix(lire(ou, a, 0), lire(ou, b, 0), m);
	vec3 n = mix(lire(ou, a, 1), lire(ou, b, 1), m);
	float sorte = COLOR.a;
	float hasard = fract(float(INSTANCE_ID) * 0.618);
	if (sorte < 0.42) {  // la lance et son fanion
		vec3 main = mix(lire(la_main, a, 0), lire(la_main, b, 0), m);
		float angle = INSTANCE_CUSTOM.w * 1.32 - 0.05;
		vec3 v = p - main;
		p = main + vec3(v.x, v.y * cos(angle) + v.z * sin(angle), v.z * cos(angle) - v.y * sin(angle));
		n = vec3(n.x, n.y * cos(angle) + n.z * sin(angle), n.z * cos(angle) - n.y * sin(angle));
	}
	if (UV.y > 0.0) {  // les étoffes : tenues d'un bord, l'autre claque au vent
		float t = horloge * (4.0 + 9.0 * vent) + hasard * 40.0;
		float onde = sin(t - UV.y * 5.0 + p.z * 3.0) * 0.6 + sin(t * 1.7 + p.x * 6.0) * 0.4;
		float libre = UV.y * UV.y * (0.25 + 0.75 * vent);
		if (sorte > 0.6) {  // la housse : elle s'ouvre et bat contre les jambes
			p.x += sign(p.x) * libre * (0.05 + 0.09 * onde);
			p.z -= libre * 0.16 * vent;
			p.y += libre * (0.05 + 0.06 * onde) * vent;
		} else {
			p.y += libre * (onde * 0.16 - 0.35 * (1.0 - vent));
			p.x += libre * onde * 0.08;
			p.z += libre * 0.55 * (1.0 - vent) * step(0.42, sorte);
		}
		n = normalize(n + vec3(onde * 0.35 * UV.y, 0.0, onde * 0.25 * UV.y));
	}
	repos = VERTEX;
	bord = sorte > 0.42 && sorte < 0.7 ? UV.y : 0.0;
	VERTEX = p;
	NORMAL = normalize(n);
	teinte = COLOR.rgb;
	if (sorte > 0.9 && robe.r + robe.g + robe.b > 0.0) {
		teinte *= robe;
	} else if (sorte > 0.6 && sorte < 0.7 && couleur_housse.r + couleur_housse.g + couleur_housse.b > 0.0) {
		teinte = couleur_housse;
	} else if (sorte > 0.9) {  // quatre robes, toutes sombres
		int k = int(hasard * 4.0);
		teinte *= k == 0 ? vec3(0.055, 0.034, 0.022) : k == 1 ? vec3(0.022, 0.018, 0.016) : k == 2 ? vec3(0.085, 0.048, 0.026) : vec3(0.075, 0.072, 0.070);
	} else if (sorte > 0.42 && sorte < 0.7) {
		teinte *= 0.55 + 0.6 * fract(hasard * 7.3);
	}
	acier = sorte > 0.7 && sorte < 0.9 || sorte < 0.2 ? 1.0 : 0.0;
}

void fragment() {
	ALBEDO = teinte;
	ROUGHNESS = mix(0.85, 0.6, acier);
	if (usure > 0.0) {
		float gros = bruit(repos * 4.5);
		float fin = bruit(repos * vec3(38.0, 30.0, 38.0));
		float fil = bruit(repos * vec3(9.0, 90.0, 9.0));
		vec3 c = teinte * mix(1.0, (0.52 + 0.62 * gros) * (0.80 + 0.34 * fin), usure);
		c *= 1.0 - usure * 0.30 * fil * step(0.001, bord);                  // la trame
		c *= 1.0 - usure * 0.62 * smoothstep(0.84, 0.90, bord);            // le galon du bas
		float sale = smoothstep(1.15, 0.30, repos.y + 0.55 * (gros - 0.5) + 0.25 * (fin - 0.5));
		ALBEDO = mix(c, vec3(0.050, 0.036, 0.024) * (0.6 + 0.8 * fin), sale * usure * (1.0 - 0.6 * acier));
		ROUGHNESS = mix(ROUGHNESS, 0.50 + 0.35 * fin, usure * (1.0 - acier));  // mouillé
	}
	SPECULAR = 0.3;
}
