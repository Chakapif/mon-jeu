// Ce qui reste un instant derrière une lame, une flèche ou une esquive (trainee.gd).
// UV.x : en travers (une lame : 0 à la garde, 1 à la pointe) ; UV.y : 0 tout neuf, 1 effacé ;
// UV2.x : distance parcourue (m), pour que les stries restent où elles sont nées.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform bool lame = false;
uniform float force = 1.0;
uniform float voile = 0.4;     // l'air remué, à côté du trait vif
uniform float finesse = 5.0;   // du trait vif d'un tir
uniform vec3 couleur : source_color = vec3(0.75, 0.83, 0.92);

void fragment() {
	float neuf = clamp(1.0 - UV.y, 0.0, 1.0);
	float stries = texture(bruit, vec2(UV.x * 1.9, UV2.x * 0.09)).r;
	stries = smoothstep(0.25, 0.8, stries);
	float vif;
	float air;
	if (lame) {
		vif = smoothstep(0.84, 0.96, UV.x) * (1.0 - smoothstep(0.985, 1.0, UV.x)) * neuf * neuf;
		air = pow(UV.x, 1.8) * mix(0.25, 1.0, stries) * neuf * sqrt(neuf) * voile;
	} else {
		float travers = 1.0 - abs(UV.x * 2.0 - 1.0);
		vif = pow(travers, finesse) * neuf * neuf;
		air = travers * mix(0.2, 1.0, stries) * neuf * voile;
	}
	air *= smoothstep(0.0, 0.08, UV.y);
	ALBEDO = (mix(couleur, vec3(1.0), 0.7) * vif + couleur * air) * force;
	ALPHA = clamp((vif * 0.6 + air * 0.55) * force, 0.0, 1.0);
}
