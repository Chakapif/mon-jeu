shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Un cercle à plat, dessiné par-dessus la foule : ses pieds le cacheraient. Un trait net,
// une ombre de la même couleur derrière lui, et un trait fin là où il s'arrêtera.

uniform vec4 couleur : source_color = vec4(1.0, 0.1, 0.04, 1.0);
uniform float force = 1.0;
uniform float rayon = 3.0;
uniform float bout = 0.55;
uniform float demi_cote = 4.0;
uniform float trait = 0.13;
uniform float trainee = 1.1;

void fragment() {
	float loin = length(UV - vec2(0.5)) * 2.0 * demi_cote;
	float net = 1.0 - smoothstep(trait * 0.6, trait, abs(loin - rayon));
	float derriere = step(rayon, loin) * (1.0 - smoothstep(rayon, rayon + trainee, loin)) * 0.4;
	float arrivee = (1.0 - smoothstep(0.02, 0.05, abs(loin - bout))) * 0.7;
	ALBEDO = couleur.rgb;
	ALPHA = max(max(net * 0.95, derriere), arrivee) * force;
}
