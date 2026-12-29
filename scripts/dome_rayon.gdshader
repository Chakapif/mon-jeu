shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Le rayon qui va du cristal d'une tour à son pan du dôme (dome_magique.gd).

uniform vec3 couleur : source_color = vec3(0.6, 0.3, 1.0);
uniform float allume = 1.0;
uniform float force = 1.0;

void fragment() {
	// Plein de face, éteint sur les côtés : un tube de lumière, pas un tuyau.
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float onde = 0.75 + 0.25 * sin(UV.y * 60.0 + TIME * 9.0);
	ALBEDO = mix(couleur, vec3(1.0), face * face * 0.5);
	ALPHA = pow(face, 2.0) * onde * 0.75 * allume * force;
}
