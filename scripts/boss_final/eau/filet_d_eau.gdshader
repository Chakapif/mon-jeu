shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
// Un filet d'eau aspirée : une traînée claire qui fond vers ses bords et ses deux bouts.
// Posée sur le tour d'un CylinderMesh, où UV.y va de 0 à 0,5.

uniform vec3 couleur : source_color = vec3(0.72, 0.88, 0.92);
uniform float force = 0.6;

void fragment() {
	float face = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float y = UV.y * 2.0;
	ALBEDO = couleur;
	ALPHA = force * face * face * smoothstep(0.0, 0.3, y) * smoothstep(1.0, 0.75, y) * smoothstep(1.5, 5.0, -VERTEX.z);
}
