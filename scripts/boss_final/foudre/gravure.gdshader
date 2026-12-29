shader_type spatial;
// Un trait gravé dans la pierre, où la foudre court. UV.x : mètres le long du trait ;
// UV.y : d'un bord (-1) à l'autre (1) ; COLOR.r : 1 si ce bord regarde vers le haut.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 teinte : source_color = vec3(0.79, 0.93, 1.0);
uniform float vitesse = 1.3;
uniform float force = 1.0;       // 0 : un sillon vide

float hasard(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

float bruit(float n) {
	float i = floor(n);
	float f = fract(n);
	return mix(hasard(i), hasard(i + 1.0), f * f * (3.0 - 2.0 * f));
}

void fragment() {
	float large = abs(UV.y);
	float net = fwidth(UV.y);
	// L'arête du bas prend le jour, celle du haut reste dans l'ombre.
	float arete = smoothstep(0.62, 0.78, large);
	vec3 pierre = mix(vec3(0.012, 0.014, 0.022), vec3(0.20, 0.22, 0.27), arete * COLOR.r);
	// Un courant lent, jamais éteint : rien ne clignote.
	float courant = 0.62 + 0.38 * bruit(UV.x * 2.2 - TIME * vitesse);
	float tremble = (bruit(UV.x * 7.0 + TIME * 0.9) - 0.5) * 0.35;
	float coeur = 1.0 - smoothstep(0.10, 0.46, abs(UV.y - tremble));
	float lueur = 1.0 - smoothstep(0.0, 0.85, large);
	vec3 foudre = mix(teinte, vec3(1.0), coeur * 0.6);
	ALBEDO = mix(pierre, foudre, clamp((coeur * courant + lueur * 0.28) * force, 0.0, 1.0));
	ALPHA = 1.0 - smoothstep(0.92 - net, 0.92 + net, large);
}
