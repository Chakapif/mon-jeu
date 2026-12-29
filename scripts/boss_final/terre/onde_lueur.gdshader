// Au-dessus de l'onde du cœur : des flammes d'or qui montent de sa crête et s'effacent en
// haut. Un rideau de rayon 1 ; UV.x fait le tour, UV.y descend de 0 à 1.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 lisere : source_color = vec3(1.0, 0.7, 0.2);
uniform vec3 lisere_vif : source_color = vec3(1.0, 0.94, 0.8);
uniform float pres_m = 2.5;
uniform float loin_m = 8.0;

void fragment() {
	float haut = 1.0 - UV.y;
	float n = texture(bruit, vec2(UV.x * 18.0, UV.y * 0.7 + TIME * 0.9)).r;
	float fin = texture(bruit, vec2(UV.x * 47.0, UV.y * 0.5 + TIME * 1.6)).b;
	float flamme = smoothstep(haut * 0.8, haut * 0.8 + 0.35, n * 0.8 + fin * 0.35) * (1.0 - haut);
	float a = clamp(flamme, 0.0, 1.0) * smoothstep(pres_m, loin_m, length(VERTEX));
	ALBEDO = mix(lisere, lisere_vif, smoothstep(0.5, 1.0, flamme)) * a;
	ALPHA = a * 0.55;
}
