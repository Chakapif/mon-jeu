shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Le rayon froid sur le tombeau : un cône, plus pâle sur ses bords, qui s'efface aux deux bouts.
uniform vec3 couleur : source_color = vec3(0.45, 0.65, 1.0);
uniform float force = 0.13;

void fragment() {
	float haut = UV.y * 2.0;  // 0 en haut, 1 au sol (CylinderMesh sans couvercle)
	float bord = pow(abs(dot(NORMAL, VIEW)), 1.5);
	ALBEDO = couleur;
	ALPHA = force * bord * smoothstep(0.0, 0.25, haut) * (1.0 - smoothstep(0.6, 1.0, haut) * 0.8);
}
