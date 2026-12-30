// Ce qui va frapper s'allume par le bord : la lumière court sur l'arête du corps et dans les
// creux de sa peau, le milieu garde sa matière. Se met en couche par-dessus (annonces_ver.gd).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 lisere : source_color = vec3(0.85, 0.34, 0.11);
uniform vec3 lisere_vif : source_color = vec3(1.0, 0.54, 0.23);
uniform float force : hint_range(0.0, 1.0) = 0.0;

varying vec3 ici;

void vertex() {
	ici = VERTEX;
}

void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float n = texture(bruit, ici.xz * 0.23 + ici.y * 0.17 + vec2(0.0, TIME * 0.05)).r;
	float arete = pow(1.0 - face, 2.6) * (0.65 + 0.7 * n);
	float creux = 0.35 * smoothstep(0.62, 0.8, n) * (1.0 - face * 0.6);
	float brule = clamp((arete + creux) * force * 1.5, 0.0, 1.0);
	ALBEDO = mix(lisere, lisere_vif, smoothstep(0.45, 0.95, brule)) * brule;
	ALPHA = brule * 0.9;
}
