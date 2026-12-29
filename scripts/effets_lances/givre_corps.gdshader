// Fiole de givre, sur un ennemi pris : le givre gagne son corps par plaques, d'abord
// sur ce qui regarde le ciel. Posé par-dessus ses propres matières (material_overlay).
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D nuages : filter_linear_mipmap, repeat_enable;
uniform vec3 givre : source_color = vec3(0.64, 0.72, 0.78);
uniform vec3 glace : source_color = vec3(0.26, 0.38, 0.47);
uniform float plaques = 0.40;   // part couverte quand il est ralenti
uniform float partout = 0.55;   // et quand il est gelé sur place
uniform float fond_s = 0.7;
// Pour qu'on le reconnaisse de loin : de la neige sur ce qui regarde le ciel, et un voile
// froid sur tout le corps. 0 : rien de plus (la fiole a déjà sa glace).
uniform float neige = 0.0;
uniform float voile = 0.0;
uniform vec3 blanc : source_color = vec3(0.90, 0.95, 1.0);
// En secondes, sur l'horloge de l'effet : pris, gelé, libéré.
uniform float age = 0.0;
uniform float pris_a = 0.0;
uniform float gele_a = 1000.0;
uniform float fin_a = 1000.0;

varying vec3 ou;
varying float prise;

void vertex() {
	prise = plaques * smoothstep(0.0, 0.4, age - pris_a);
	prise = mix(prise, partout, smoothstep(0.0, 0.3, age - gele_a));
	prise *= 1.0 - smoothstep(0.0, fond_s, age - fin_a);
	ou = VERTEX;
	VERTEX += NORMAL * 0.012;
}

void fragment() {
	float gros = texture(nuages, ou.xy * 0.45 + ou.z * 0.31).r;
	float fin = texture(nuages, ou.zy * 1.7 + ou.x * 0.9).r;
	float ciel = dot(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz) * 0.5 + 0.5;
	float seuil = 1.0 - prise;
	float couvre = smoothstep(seuil - 0.10, seuil + 0.18, gros * 0.55 + fin * 0.25 + ciel * 0.35) * smoothstep(0.0, 0.1, prise);
	float bord = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float paillette = smoothstep(0.66, 0.76, texture(nuages, ou.xy * 3.1 + VIEW.xy * 0.35).r) * couvre;

	// Une croûte grenue, plus claire où elle est épaisse : on reconnaît le corps dessous.
	NORMAL = normalize(NORMAL + vec3(fin - 0.5, gros - 0.5, 0.0) * 0.8);
	ALBEDO = mix(glace, givre, smoothstep(0.34, 0.66, fin * 0.6 + gros * 0.4)) * mix(0.75, 1.0, couvre);
	ROUGHNESS = 0.4;
	SPECULAR = 0.6;
	EMISSION = givre * (bord * prise * 0.12 + paillette * 0.35);
	ALPHA = clamp(couvre * mix(0.50, 0.86, smoothstep(0.35, 0.65, fin)) + bord * prise * 0.45, 0.0, 0.88);

	float tient = clamp(prise / max(plaques, 0.01), 0.0, 1.0);
	float froid = voile * tient;
	ALBEDO = mix(ALBEDO, givre, froid * (1.0 - couvre));
	ALPHA = max(ALPHA, froid);
	float couche = neige * tient * smoothstep(0.68, 0.84, ciel + (fin - 0.5) * 0.3);
	ALBEDO = mix(ALBEDO, blanc, couche);
	EMISSION += blanc * couche * 0.22;  // la nuit, on la voit encore
	ALPHA = max(ALPHA, couche * 0.95);
}
