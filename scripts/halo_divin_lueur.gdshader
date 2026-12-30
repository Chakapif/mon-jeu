shader_type spatial;
// La lueur qui monte d'un objet divin (halo_divin.gd) : dense au milieu, rien au bord, et des
// volutes lentes. Elle s'ajoute à l'image : l'objet reste net au travers.
render_mode unshaded, blend_add, cull_front, depth_draw_never, shadows_disabled;

uniform sampler2D usure : filter_linear_mipmap, repeat_enable;
uniform vec3 lumiere : source_color = vec3(1.0, 0.7, 0.28);
uniform float force = 0.22;

void fragment() {
	float milieu = pow(clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 2.5);
	float haut = 1.0 - clamp(UV.y * 2.0, 0.0, 1.0);  // les côtés d'un CylinderMesh : 0 en haut, 0,5 en bas
	float monte = smoothstep(0.0, 0.12, haut) * pow(1.0 - haut, 1.6);
	float volutes = texture(usure, vec2(UV.x * 2.0 + haut * 0.15, haut * 0.5 - TIME * 0.035)).r;
	ALBEDO = lumiere;
	ALPHA = force * milieu * monte * (0.35 + 1.1 * volutes);
}
