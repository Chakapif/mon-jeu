// Terre, cailloux, éclats de verre, brins d'herbe : ils partent, retombent, rebondissent
// une fois, restent au sol, puis s'y enfoncent. Un seul dessin, aucun calcul du processeur.
//   place : le départ, au sol ou plus haut ; échelle : la taille (m)
//   INSTANCE_CUSTOM : vitesse de départ (m/s), puis retard (s)
//   COLOR : r, g : tirages ; b : terre (0) ou pierre (1) ; a : encore brûlant (0 à 1)
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D terre : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D pierre : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte_terre : source_color = vec3(1.0);
uniform vec3 teinte_pierre : source_color = vec3(1.0);
uniform vec3 braise : source_color = vec3(1.0, 0.32, 0.06);
uniform vec3 pied = vec3(0.0);  // le sol, au centre de l'effet
uniform vec3 pente = vec3(0.0, 1.0, 0.0);  // la normale du sol, à cet endroit
uniform float age = 0.0;
uniform float gravite = 15.0;
uniform float reste_s = 4.0;
uniform float brillant = 0.0;

varying float chaud;
varying float genre;
varying float nuance;

mat3 tourner(vec3 axe, float a) {
	float c = cos(a);
	float s = sin(a);
	float o = 1.0 - c;
	return mat3(
		vec3(o * axe.x * axe.x + c, o * axe.x * axe.y + axe.z * s, o * axe.x * axe.z - axe.y * s),
		vec3(o * axe.x * axe.y - axe.z * s, o * axe.y * axe.y + c, o * axe.y * axe.z + axe.x * s),
		vec3(o * axe.x * axe.z + axe.y * s, o * axe.y * axe.z - axe.x * s, o * axe.z * axe.z + c));
}

void vertex() {
	float taille = length(MODEL_MATRIX[0].xyz);
	vec3 v = INSTANCE_CUSTOM.xyz;
	float t = max(age - INSTANCE_CUSTOM.w, 0.0);
	float vers_haut = max(dot(v, pente), 0.0);
	float g = gravite * pente.y;
	float depart = max(dot(MODEL_MATRIX[3].xyz - pied, pente), 0.0);
	float vol = (vers_haut + sqrt(vers_haut * vers_haut + 2.0 * g * depart)) / g;
	float rebond = vers_haut * 0.34;
	float t1 = min(t, vol);
	float t2 = clamp(t - vol, 0.0, 2.0 * rebond / g);
	vec3 a_plat = v - pente * vers_haut;
	vec3 ou = a_plat * (t1 + t2 * 0.4) + pente * (vers_haut * t1 - 0.5 * g * t1 * t1);
	ou += pente * (rebond * t2 - 0.5 * g * t2 * t2);
	// Au bout de son temps, il s'enfonce.
	float fin = reste_s * mix(0.7, 1.0, COLOR.r);
	ou -= pente * taille * 1.3 * smoothstep(fin, fin + 1.1, t);

	vec3 axe = normalize(vec3(COLOR.r - 0.5, COLOR.g - 0.4, fract(COLOR.r * 7.1) - 0.5) + vec3(0.001));
	mat3 r = tourner(axe, COLOR.g * TAU + (t1 + t2) * mix(3.0, 13.0, COLOR.r));
	vec3 etire = vec3(mix(0.65, 1.25, COLOR.g), mix(0.55, 1.0, COLOR.r), 1.0);
	NORMAL = normalize(r * (NORMAL / etire));
	VERTEX = r * (VERTEX * etire) * step(0.0001, t) + ou / taille;
	chaud = COLOR.a * exp(-t * 2.4);
	genre = COLOR.b;
	nuance = mix(0.7, 1.15, fract(COLOR.g * 5.3));
}

void fragment() {
	vec3 sol = texture(terre, UV * 0.4 + nuance).rgb * teinte_terre;
	vec3 roche = texture(pierre, UV * 0.3 + nuance).rgb * teinte_pierre;
	ALBEDO = mix(sol, roche, genre) * nuance;
	ROUGHNESS = mix(1.0, 0.12, brillant);
	SPECULAR = mix(0.2, 0.7, brillant);
	EMISSION = braise * chaud * 3.0 + vec3(0.5, 0.62, 0.68) * brillant * 0.12;
}
