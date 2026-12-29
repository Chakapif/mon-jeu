// La lave que l'éruption lance : des gouttes étirées par leur vitesse, blanches de chaleur en
// partant, puis orange, rouges, et noires en retombant. INSTANCE_CUSTOM : angle, deux tirages,
// retard. La pose de l'instance dit d'où elle part.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "incandescent.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float age = 0.0;
uniform float vie_s = 1.3;
uniform float haut_m = 6.0;    // le plus haut qu'elles montent
uniform float ecarte_ms = 3.0;  // de combien elles s'écartent, par seconde
uniform float gros_m = 0.3;

varying float chaleur;
varying float tirage;

void vertex() {
	vec4 h = INSTANCE_CUSTOM;
	float t = max(age - h.w * 0.28 * vie_s, 0.0);
	float g = 20.0;
	float saut = sqrt(2.0 * g * haut_m * mix(0.12, 1.0, h.y));
	vec2 sens = vec2(cos(h.x * TAU), sin(h.x * TAU)) * ecarte_ms * mix(0.1, 1.0, h.z);
	vec3 vitesse = vec3(sens.x, saut - g * t, sens.y);
	vec3 ici = MODEL_MATRIX[3].xyz + vec3(sens.x * t, saut * t - 0.5 * g * t * t, sens.y * t);
	vec3 axe = normalize(vitesse);
	vec3 vers = normalize(CAMERA_POSITION_WORLD - ici);
	vec3 cote = normalize(cross(axe, vers) + vec3(0.0001, 0.0, 0.0));
	tirage = fract(h.y * 37.1 + h.z * 11.3);
	float taille = gros_m * mix(0.12, 1.0, pow(tirage, 8.0)) * step(0.0001, t) * step(MODEL_MATRIX[3].y - 0.2, ici.y);
	float longue = taille * (1.4 + length(vitesse) * 0.30);  // le fil qu'elle laisse dans l'œil
	// Les petites refroidissent vite, le cœur des grosses reste rouge jusqu'au sol.
	chaleur = clamp(1.05 - 0.95 * pow(t / (vie_s * mix(0.55, 1.1, tirage)), 0.9), 0.0, 1.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(ici + cote * VERTEX.x * taille + axe * VERTEX.y * longue, 1.0);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	// Une goutte déchirée : ronde devant, effilochée derrière.
	float n = texture(bruit, UV * vec2(0.35, 0.8) + tirage * 7.0).r - 0.5;
	float m = texture(bruit, UV * vec2(0.9, 1.7) + tirage * 3.0).b - 0.5;
	float large = sqrt(max(1.0 - p.y * p.y, 0.0)) * mix(0.35, 1.0, smoothstep(1.0, -0.6, p.y));
	float d = abs(p.x + n * 0.7) - large * (0.75 + m * 0.9);
	float a = 1.0 - smoothstep(-0.30, 0.02, d);
	if (a < 0.01) {
		discard;
	}
	// Le milieu est encore blanc quand le bord a déjà pris.
	float coeur = clamp(-d * 1.5, 0.0, 1.0);
	float c = clamp(chaleur * (0.62 + 0.55 * coeur) + m * 0.22 - 0.12 * smoothstep(0.0, 1.0, p.y), 0.0, 1.0);
	ALBEDO = (incandescent(c) + vec3(0.012, 0.009, 0.008)) * a;
	ALPHA = a;
}
