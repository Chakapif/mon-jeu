shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
// Une volée d'oiseaux noirs : tout le mouvement est ici, le processeur n'y touche pas.
// INSTANCE_CUSTOM : départ dans le tour, rayon, hauteur, allure (chacun de 0 à 1).

uniform float envol = 0.0;        // 0 : posés au sol ; 1 : en l'air
uniform float rayon_m = 20.0;
uniform float hauteur_m = 38.0;  // du rempart, ils volent sur le ciel, au-dessus des montagnes
uniform float tour_s = 11.0;
uniform vec3 plume : source_color = vec3(0.05, 0.05, 0.06);
uniform vec3 clarte : source_color = vec3(0.58, 0.63, 0.72);  // la lueur du sol, sous leurs ailes
varying float bas;

void vertex() {
	vec4 a_lui = INSTANCE_CUSTOM;
	float allure = mix(0.8, 1.25, a_lui.w);
	float tour = TIME / tour_s * allure * TAU + a_lui.x * TAU;
	// Ils ne partent pas tous ensemble.
	float en_l_air = smoothstep(a_lui.x * 0.5, a_lui.x * 0.5 + 0.5, envol);
	float loin = rayon_m * mix(0.35, 1.0, a_lui.y);
	float bat = sin(TIME * mix(9.0, 13.0, a_lui.w) + a_lui.x * 40.0);
	float plane = smoothstep(-0.2, 0.6, sin(tour * 2.0 + a_lui.z * 9.0));  // des moments sans battre
	VERTEX.y += abs(VERTEX.x) * mix(bat * 0.75, 0.22, plane) * en_l_air;
	vec2 sens = vec2(cos(tour), sin(tour));
	vec2 devant = vec2(-sens.y, sens.x);
	vec3 corps = vec3(sens.x * VERTEX.x + devant.x * VERTEX.z, VERTEX.y - VERTEX.x * 0.3 * en_l_air,
		sens.y * VERTEX.x + devant.y * VERTEX.z);
	float haut = hauteur_m * mix(0.6, 1.0, a_lui.z) + sin(tour * 1.7 + a_lui.y * 6.0) * 1.6;
	bas = 1.0 - smoothstep(4.0, hauteur_m * 1.1, haut * en_l_air);
	VERTEX = corps + vec3(sens.x * loin, haut, sens.y * loin) * en_l_air
		+ vec3(sens.x, 0.0, sens.y) * loin * 0.4 * (1.0 - en_l_air);
}

void fragment() {
	ALBEDO = plume;
	ROUGHNESS = 0.9;
	// Sur un ciel noir, des oiseaux noirs ne se verraient pas : la lueur les détache.
	EMISSION = clarte * mix(0.18, 0.26, bas);
}
