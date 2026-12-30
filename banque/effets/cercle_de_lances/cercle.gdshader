// Ce qui dit la hauteur du cercle de lances basses : un voile debout, avec un trait vif à
// la hauteur exacte qu'il faut sauter ; et au sol, la bande exacte qui blesse.
// UV.x : l'angle, de 0 à 1 ; UV.y : de bas en haut, ou de dedans à dehors. UV2.x : 1 au sol.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(0.28, 0.04, 0.01);
uniform vec3 clair : source_color = vec3(0.75, 0.32, 0.1);
uniform float rayon = 5.0;
uniform float hauteur = 0.8;
uniform float epaisseur = 0.4;
uniform float force = 1.0;

void vertex() {
	vec2 sens = vec2(cos(UV.x * TAU), sin(UV.x * TAU));
	float r = max(rayon + (UV.y * 2.0 - 1.0) * epaisseur * UV2.x, 0.0);
	VERTEX = vec3(sens.x * r, mix(UV.y * hauteur, 0.08, UV2.x), sens.y * r);
}

void fragment() {
	float n = texture(bruit, vec2(UV.x * 9.0, UV.y * 0.15 - TIME * 0.25)).r;
	float pixel = max(fwidth(UV.y), 0.001);
	float lumiere;
	float couvre = 0.0;  // le trait à sauter reste net, même sur un sol clair
	vec3 teinte = couleur;
	if (UV2.x > 0.5) {
		float bord = min(UV.y, 1.0 - UV.y);
		lumiere = (1.0 - smoothstep(0.03, 0.03 + pixel, bord)) * (0.1 + 0.6 * n) + 0.12 * n * n * n;
	} else {
		float large = max(0.05, pixel * 1.5);
		float haut = smoothstep(1.0 - large - pixel, 1.0 - large, UV.y);
		lumiere = haut * (0.9 + 0.4 * n) + 0.35 * n * pow(1.0 - UV.y, 2.0);
		teinte = mix(couleur, clair, haut);
		couvre = haut;
	}
	ALBEDO = teinte * lumiere * force;
	ALPHA = couvre * force;
}
