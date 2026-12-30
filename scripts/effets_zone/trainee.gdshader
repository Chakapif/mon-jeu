// La traînée du coup de griffe : trois entailles du vide, au tranchant à peine doré. UV.x : en travers, 1 au
// tranchant ; UV.y : le long du coup.
shader_type spatial;
render_mode cull_disabled, unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(0.4, 0.2, 1.0);
uniform vec3 lisere : source_color = vec3(1.0, 0.7, 0.2);
uniform vec3 lisere_vif : source_color = vec3(1.0, 0.95, 0.8);
uniform float age = 0.0;
uniform float duree_s = 0.28;

void fragment() {
	float tete = clamp(age / duree_s, 0.0, 1.0) * 2.8;
	float passe = 1.0 - smoothstep(tete - 0.03, tete + 0.03, UV.y);
	float suit = smoothstep(tete - 1.8, tete - 0.5, UV.y);
	float n = texture(bruit, vec2(UV.x * 0.3, UV.y * 1.3)).b;
	float fil = smoothstep(0.86, 0.99, UV.x);
	float a = passe * suit * smoothstep(0.0, 0.9, UV.x) * mix(0.55 + 0.7 * n, 1.0, fil);
	ALBEDO = mix(couleur * 0.6, mix(lisere, lisere_vif, smoothstep(0.93, 1.0, UV.x)), fil) * a;
	ALPHA = clamp(a * 0.85, 0.0, 1.0);
}
