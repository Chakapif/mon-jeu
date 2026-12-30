// Ce qui jaillit d'un coup du Ver : le sable, ou l'acide. Donner l'écume (de 0 à 1) et la
// minceur (1 : la lumière passe au travers).
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform int sorte = 0;  // 0 : sable, 1 : acide
uniform vec3 teinte : source_color = vec3(0.5, 0.44, 0.36);
// En mètres de la caméra : troué avant la première, entier après la seconde. Un danger passé à
// fondu_arbres.gd, effacer_aussi(), les reçoit de lui ; sinon, celles-ci.
uniform float distance_fade_min_distance = 2.5;
uniform float distance_fade_max_distance = 7.0;
uniform float distance_fade_reste = 0.12;  // ce qu'il en reste tout près

const vec3 ECUME = vec3(0.42, 0.47, 0.24);

// Vrai s'il faut trouer ce point : tout près de la caméra, ce qui coule ou tombe ne cache pas le héros.
bool trop_pres(vec2 pixel, float loin) {
	return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715)))) > mix(distance_fade_reste, 1.0, smoothstep(distance_fade_min_distance, distance_fade_max_distance, loin));
}

// L'acide est sombre et trouble dans son épaisseur, vif sur ses bords, blanchi d'écume.
vec3 acide_mat(float ecume) {
	return mix(teinte * 0.09, ECUME, ecume);
}

vec3 acide_luit(float ecume, float mince) {
	return teinte * (0.07 + 0.55 * mince * mince) * (1.0 - 0.6 * ecume) + ECUME * 0.16 * ecume;
}
