// Des blocs de roche arrachés au sol pendant l'annonce (roche.gd, bloc()). Le long d'un
// rayon : ils se soulèvent au bord de la ligne, puis le coup les jette sur les côtés. Autour
// d'une boule : ils tournent, montent, et elle les avale. Un par instance, posé au sol.
// INSTANCE_CUSTOM : distance à celui qui frappe (0 à 1), tirage, puis un sens (x, z) : celui
// où le coup le jette ou, s'il tourne, ce qui le sépare du milieu, en mètres.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled, shadows_disabled, fog_disabled;
#include "annonces/limite.gdshaderinc"

uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);
uniform vec3 pierre : source_color = vec3(0.3, 0.29, 0.36);
uniform float part = 0.0;
uniform float age = -1.0;
uniform float onde_s = 0.2;
uniform float taille_m = 0.6;   // les plus gros
uniform float monte_m = 1.2;    // jusqu'où montent les plus légers
uniform bool tourne = false;
uniform float hauteur = 4.0;    // de la boule qui les avale
uniform float avale_a = 0.92;

varying float dessous;

mat3 tourner(vec3 axe, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	vec3 t = axe * (1.0 - c);
	return mat3(vec3(t.x * axe.x + c, t.x * axe.y + s * axe.z, t.x * axe.z - s * axe.y),
			vec3(t.y * axe.x - s * axe.z, t.y * axe.y + c, t.y * axe.z + s * axe.x),
			vec3(t.z * axe.x + s * axe.y, t.z * axe.y - s * axe.x, t.z * axe.z + c));
}

void vertex() {
	float a = INSTANCE_CUSTOM.y;
	float b = fract(a * 7.31);
	float c = fract(a * 29.3);
	vec2 sens = INSTANCE_CUSTOM.zw;
	float grand = taille_m * mix(0.3, 1.0, c * c) * dans_la_limite(MODEL_MATRIX[3].xyz);
	float leve = smoothstep(0.03 + 0.35 * a, 0.35 + 0.6 * a, part);
	float t = max(age - INSTANCE_CUSTOM.x * onde_s, 0.0) * step(0.0, age);
	float angle = leve * (0.4 + 1.6 * b) + sin(TIME * 31.0 + a * 50.0) * 0.03 * part;
	// Il s'arrache, puis flotte en tremblant ; les petits montent plus haut.
	vec3 va = vec3(0.0, mix(-0.5 * grand, monte_m * mix(1.0, 0.25, c) * mix(0.5, 1.0, b), leve) + leve * 0.05 * sin(TIME * 5.0 + a * 40.0), 0.0);
	if (tourne) {
		float avale = smoothstep(avale_a - 0.12, avale_a + 0.04, part);
		float tour = -part * part * mix(3.0, 5.5, b) * leve;
		vec2 ici = vec2(sens.x * cos(tour) - sens.y * sin(tour), sens.x * sin(tour) + sens.y * cos(tour));
		va.xz = ici * (1.0 - avale) - sens;
		va.y = mix(va.y, hauteur, avale);
		grand *= 1.0 - avale;
		angle += TIME * mix(0.6, 1.6, b) * leve;
	} else {
		va.xz += sens * t * mix(5.0, 12.0, b);
		va.y += t * mix(2.0, 6.0, fract(a * 17.7)) - 9.0 * t * t;
		angle += t * mix(4.0, 11.0, b);
		grand *= 1.0 - smoothstep(0.7, 1.1, t);
	}
	mat3 pose = tourner(normalize(vec3(b - 0.5, 0.4 * (a - 0.5), fract(a * 17.7) - 0.5) + vec3(0.001)), angle);
	VERTEX = pose * VERTEX * grand * smoothstep(0.0, 0.1, leve) + va;
	NORMAL = pose * NORMAL;
	dessous = clamp(0.5 - 0.7 * NORMAL.y, 0.0, 1.0) * leve;
}

void fragment() {
	ALBEDO = pierre * 1.5;  // une cassure fraîche est plus claire que la dalle
	ROUGHNESS = 1.0;
	// La lumière du vide les prend par en dessous.
	EMISSION = magie * dessous * dessous * 0.9;
}
