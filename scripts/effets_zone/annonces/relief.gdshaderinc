// La hauteur du vrai sol sous la zone, pour ce qui n'est pas une dalle plate. Une petite
// image, un point tous les mètres environ (effet_zone.gd). Sans elle : 0 partout.
uniform sampler2D relief : filter_linear, repeat_disable, hint_default_black;
uniform vec4 relief_cadre = vec4(0.0, 0.0, 1.0, 1.0);  // son coin, puis sa taille, en mètres

float sol_a(vec2 p) {
	return textureLod(relief, (p - relief_cadre.xy) / relief_cadre.zw, 0.0).r;
}
