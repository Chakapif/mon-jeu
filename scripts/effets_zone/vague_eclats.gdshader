// Les éclats que la vague de roche jette devant elle : très haut au loin, sous la hauteur à
// sauter quand elle arrive aux pieds. Au coup, ils partent du milieu dans tous les sens. INSTANCE_CUSTOM : angle, deux tirages, rang.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled, shadows_disabled, fog_disabled;

#include "vague.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 roche : source_color = vec3(0.055, 0.05, 0.075);
uniform vec3 dessus : source_color = vec3(0.17, 0.16, 0.155);  // le sol, tel qu'il était
uniform vec3 magie : source_color = vec3(0.7, 0.42, 1.0);
uniform float rayon = 5.0;
uniform float rayon_max = 9.0;
uniform float force = 1.0;
uniform float age = -1.0;
uniform float reste_s = 0.8;

varying float dessous;
varying vec2 grain;     // où lire la roche sur cette face, en mètres
varying float face;
varying float au_jour;  // 1 : la face qui était le sol

void vertex() {
	float a = INSTANCE_CUSTOM.y;
	float b = INSTANCE_CUSTOM.z;
	float angle = INSTANCE_CUSTOM.x * TAU;
	vec2 sens = vec2(cos(angle), sin(angle));
	float loin = au_large(rayon);
	float gros = mix(0.06, 0.26, a * a) * mix(1.0, 2.6, loin);
	float r;
	float y;
	float la = 1.0;  // ceux qui passeraient devant le héros ou le boss s'effacent
	float t;
	if (age < 0.0) {
		// Arrachés à la crête, ils montent, puis retombent devant elle.
		t = fract(TIME * mix(0.7, 1.7, b) + a * 13.0);
		r = max(rayon + 0.4 * loin + 0.25 - t * mix(0.5, 1.5 + 2.2 * loin, b), 0.0);
		y = sommet_a(rayon) * mix((0.55 + 1.6 * t - 2.3 * t * t) * mix(0.75, 1.0, a), 0.2 + mix(1.2, 3.6, fract(a * 7.7)) * t * (1.0 - t), loin);
		// Autant au mètre quand elle se resserre.
		gros *= smoothstep(0.0, 0.1, t) * smoothstep(0.0, 0.08, max(rayon / rayon_max, 0.2) - INSTANCE_CUSTOM.w) * force;
	} else {
		t = age;
		// L'air les freine vite : ils sont déjà loin à la première image.
		r = 0.4 + mix(1.0, 7.0, b) * (1.0 - exp(-5.0 * t));
		y = 0.2 + mix(1.0, 4.5, fract(a * 7.7)) * (1.0 - exp(-5.0 * t)) - 5.0 * t * t;
		gros *= mix(0.9, 1.9, a) * (1.0 - smoothstep(0.5, 0.95, age / reste_s));
	}
	vec3 place = (MODEL_MATRIX * vec4(sens.x * r, 0.0, sens.y * r, 1.0)).xyz;
	la = 1.0 - smoothstep(-0.2, 0.2, y - plafond(place, CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz, gros, 0.0) - max(age, 0.0) * 40.0);
	float tour = t * mix(5.0, 14.0, b) + a * 9.0;
	mat3 roule = mat3(vec3(sens.x, 0.0, sens.y), vec3(0.0, 1.0, 0.0), vec3(-sens.y, 0.0, sens.x))
			* mat3(vec3(cos(tour), sin(tour), 0.0), vec3(-sin(tour), cos(tour), 0.0), vec3(0.0, 0.0, 1.0));
	// Chaque face est plate : elle prend l'image de la roche par le côté qu'elle regarde.
	vec3 regarde = abs(NORMAL);
	vec3 ici_m = VERTEX * mix(0.15, 0.7, a * a);
	grain = (regarde.y > max(regarde.x, regarde.z) ? ici_m.xz : (regarde.x > regarde.z ? ici_m.zy : ici_m.xy)) * 1.1 + vec2(a, b) * 7.0;
	au_jour = smoothstep(0.75, 0.9, NORMAL.y);
	face = CUSTOM0.w;
	// Des esquilles, pas des cailloux ronds.
	VERTEX = roule * (VERTEX * vec3(1.7, mix(0.3, 0.6, b), 0.8)) * gros * la + vec3(sens.x * r, y, sens.y * r);
	NORMAL = roule * NORMAL;
	dessous = clamp(0.4 - 0.7 * NORMAL.y, 0.0, 1.0);
}

void fragment() {
	// La même roche que les dalles de la vague (vague.gdshader).
	float n = texture(bruit, grain).r;
	float fin = texture(bruit, grain * 3.7 + 0.2).b;
	ALBEDO = mix(mix(roche, dessus, 0.35), dessus, 0.75 * au_jour) * mix(0.45, 1.7, 0.3 * face + 0.5 * n + 0.2 * fin);
	ROUGHNESS = 1.0;
	EMISSION = magie * dessous * 0.16;
}
