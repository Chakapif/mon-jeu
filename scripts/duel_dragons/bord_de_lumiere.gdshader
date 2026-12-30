// Un bord de lumière froide sur le corps d'un petit de Cethiel : devant elle, il se détache.
// Ni or (à parer), ni braise (à esquiver).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 teinte : source_color = vec3(0.55, 0.7, 1.0);
uniform float force = 1.0;

void fragment() {
	float bord = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = teinte * force * (0.06 + pow(bord, 2.5));
}
