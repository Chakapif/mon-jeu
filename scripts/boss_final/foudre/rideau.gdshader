shader_type spatial;
// Un mur d'électricité : un voile léger, des filets de foudre qui courent dessus, et des
// bords nets pour voir où il finit. Une seule couleur : rouge, on dashe au travers ;
// jaune, on pare ; blanc bleuté, il ne laisse passer personne.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 teinte : source_color = vec3(0.7, 0.9, 1.0);
uniform vec2 taille = vec2(4.0, 3.0); // en mètres : les filets gardent la même grosseur
uniform float voile : hint_range(0.0, 1.0) = 0.22;
uniform float force : hint_range(0.0, 1.0) = 1.0;
uniform float bord_net : hint_range(0.0, 1.0) = 1.0; // 0 : la pierre autour montre déjà où il finit

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x),
		mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), f.x), f.y);
}

float filet(vec2 p, float vitesse) {
	float t = abs(bruit(p + vec2(0.0, -TIME * vitesse)) + 0.5 * bruit(p * 2.3 + vec2(TIME * 0.7, 0.0)) - 0.75);
	return 1.0 - smoothstep(0.0, 0.10, t);
}

void fragment() {
	vec2 p = UV * taille;
	vec2 au_bord = min(p, taille - p);
	float bord = (1.0 - smoothstep(0.04, 0.16, min(au_bord.x, au_bord.y))) * bord_net;
	float eclairs = max(filet(p * vec2(0.55, 1.1), 1.4), filet(p.yx * 0.9 + 17.0, -1.0) * 0.8);
	ALBEDO = mix(teinte, vec3(1.0), clamp(eclairs * 0.55 + bord * 0.35, 0.0, 1.0));
	ALPHA = clamp(voile + eclairs * 0.75 + bord * 0.8, 0.0, 1.0) * force;
}
