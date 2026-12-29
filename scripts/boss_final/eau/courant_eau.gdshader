shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// Un courant sous l'eau : une soie d'eau vive, tissée de fils qui ondulent, et des paquets
// d'écume qui la remontent. Chaque paquet a sa tête, pâle, et sa traîne qui se défait
// derrière : on voit le sens même sur une image arrêtée. Aucun bord : l'eau se mêle à l'eau.
// Fort : large, rapide, plein d'écume. Faible : mince, lent, presque clair.

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec4 couleur : source_color = vec4(0.6, 0.95, 1.0, 0.55);
uniform float vitesse = 9.0;
uniform float presence = 1.0;
uniform float force = 1.0;
// 1 : un courant dangereux. L'eau y rougeoie, et l'écume bat.
uniform float brulant = 0.0;

// Des fils très étirés dans le sens du courant : le creux du bruit, resserré.
float fils(vec2 p, float serre) {
	float n = texture(bruit, p).r;
	float f = clamp(1.0 - abs(n - 0.5) * serre, 0.0, 1.0);
	return f * f;
}

float paquets(vec2 uv, float couloirs, float pas, float allure, float graine) {
	float x = uv.x * couloirs;
	float rang = floor(x);
	float hasard = fract(sin(rang * 12.9898 + graine) * 43758.5453);
	float avance = fract((uv.y - TIME * vitesse * allure * mix(0.85, 1.15, hasard)) / (pas * mix(0.75, 1.35, hasard)) + hasard);
	// La tête est devant (vers les UV.y qui montent), la traîne s'éteint derrière.
	float tete = avance * avance * avance * smoothstep(1.0, 0.88, avance);
	float flanc = sin(fract(x) * PI);
	return tete * flanc * flanc;
}

void fragment() {
	// UV.x en travers (0 à 1), UV.y en mètres dans le sens du courant, UV2.x : mètres jusqu'au bout.
	float large = mix(0.45, 1.0, force);
	float travers = (UV.x - 0.5) * 2.0 / large;
	float file = UV.y - TIME * vitesse;
	// Une longue ondulation, la même pour tout : les fils se croisent sans se déchirer.
	float houle = textureLod(bruit, vec2(0.31, UV.y * 0.011 - TIME * 0.05), 1.0).r - 0.5;
	float x = travers + houle * 0.7 * (1.0 - travers * travers * 0.5);
	float soie = fils(vec2(x * 0.34, file * 0.012), 7.0) * 0.8
		+ fils(vec2(x * 0.71 + 0.37, (file - TIME * vitesse * 0.3) * 0.021), 8.0) * 0.7;
	float grain = texture(bruit, vec2(x * 1.9, file * 0.16)).r;
	vec2 tordu = vec2(x * 0.5 + 0.5, UV.y);
	float ecume = paquets(tordu, 9.0, 11.0, 1.0, 3.1) + paquets(tordu + vec2(0.041, 0.0), 17.0, 7.0, 1.2, 8.7) * 0.8;
	// L'écume est faite de billes : le grain la troue, la traîne plus que la tête.
	ecume *= smoothstep(0.30, 0.62, grain + ecume * 0.35);
	ecume *= mix(0.5, 1.0, force);
	float corps = 1.0 - smoothstep(0.30, 1.0, abs(travers) + (grain - 0.5) * 0.35);
	float bout = mix(0.2, 1.0, smoothstep(0.0, 3.5, UV2.x));
	vec3 teinte = mix(couleur.rgb, vec3(dot(couleur.rgb, vec3(0.3, 0.55, 0.15))), 0.4);
	vec3 pale = mix(vec3(0.74, 0.87, 0.89), teinte * 1.5, brulant);
	float clair = clamp(ecume * 1.1 + soie * 0.38, 0.0, 1.0);
	ALBEDO = mix(teinte * 0.62, pale, clair) * (1.0 + brulant * 0.8 * clair);
	ALPHA = clamp(0.13 + soie * 0.36 + ecume * 1.05, 0.0, 0.92) * corps * bout * min(couleur.a * 1.6, 1.0) * presence * mix(0.62, 1.0, force);
}
