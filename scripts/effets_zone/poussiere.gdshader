// Éclats et fumée d'un coup, en un seul dessin chacun, sans aucun calcul du processeur.
// Une instance par grain, posée au sol ; INSTANCE_CUSTOM : retard (part de l'onde), deux
// tirages, taille en mètres.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "annonces/limite.gdshaderinc"

const int NEANT = 3;

uniform int allure = 0;
uniform bool fumee = false;
uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 8 × 8 images
uniform vec3 couleur : source_color = vec3(1.0, 0.16, 0.12);
uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);
uniform float opacite = 0.4;
uniform float onde_s = 0.12;
uniform float vie_s = 1.0;
uniform float age = 0.0;

varying float k;
varying float brille;

void vertex() {
	float a = INSTANCE_CUSTOM.y;
	float b = INSTANCE_CUSTOM.z;
	float t = max(age - INSTANCE_CUSTOM.x * onde_s, 0.0);
	k = clamp(t / (vie_s * mix(0.6, 1.0, b)), 0.0, 1.0);
	vec3 ou = MODEL_MATRIX[3].xyz;
	float tour = a * TAU;
	vec3 cote = vec3(cos(tour), 0.0, sin(tour));
	if (fumee) {
		ou += cote * sqrt(k) * 0.7 + vec3(0.0, 0.3 + k * mix(0.5, 1.6, b), 0.0);
	} else if (allure == NEANT) {
		// Projeté par le rayon, puis aspiré par le trou.
		ou += cote * t * mix(0.3, 1.4, a) + vec3(0.0, t * mix(2.0, 6.5, b) - 7.0 * t * t, 0.0);
	} else {
		ou += cote * t * mix(0.6, 3.0, b) + vec3(0.0, t * mix(3.0, 8.0, fract(a * 9.7)) - 9.0 * t * t, 0.0);
	}
	float taille = INSTANCE_CUSTOM.w * (fumee ? mix(0.5, 1.35, sqrt(k)) : 1.0 - k * 0.7) * step(0.0001, t) * dans_la_limite(MODEL_MATRIX[3].xyz);
	float angle = tour * 3.0 + (fumee ? 0.4 : 9.0) * t * (b - 0.5);
	vec2 coin = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * VERTEX.xy * taille;
	if (!fumee) {
		coin.x *= mix(0.35, 1.0, abs(sin(t * 11.0 + tour)));  // l'éclat tourne sur lui-même
	}
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ou, 1.0));
	VERTEX = vec3(coin, 0.0);
	brille = step(0.55, fract(a * 23.3));
}

void fragment() {
	if (fumee) {
		float n = k * 50.0;
		vec2 un = (UV + vec2(mod(floor(n), 8.0), floor(floor(n) / 8.0))) / 8.0;
		vec2 deux = (UV + vec2(mod(floor(n) + 1.0, 8.0), floor((floor(n) + 1.0) / 8.0))) / 8.0;
		vec4 t = mix(texture(planche, un), texture(planche, deux), fract(n));
		float a = t.a * opacite * smoothstep(0.0, 0.08, k) * (1.0 - k) * smoothstep(0.8, 3.0, length(VERTEX));
		ALBEDO = (magie * 0.22 + couleur * 0.1 * (1.0 - k)) * t.r * a;
		ALPHA = a;
	} else {
		// Un éclat à trois pointes, sombre ou encore brûlant.
		vec2 p = UV * 2.0 - 1.0;
		float forme = step(abs(p.x) * 1.3 + p.y * 0.7, 0.62) * step(-0.85, p.y);
		vec3 chaud = mix(couleur, magie, allure == NEANT ? 0.85 : 0.2);
		float fin = 1.0 - k * k;
		ALBEDO = ((chaud + vec3(0.25, 0.12, 0.05)) * brille * 1.2 * (1.0 - k) + vec3(0.05, 0.04, 0.08)) * forme * fin;
		ALPHA = forme * fin * mix(0.95, 0.5, brille);
	}
}
