// Le sceau qui descend sur celui qui doit parer : une bande de signes gravés dans la lumière,
// les mêmes que sur les arches, qui tourne lentement. Sur un cylindre ouvert.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D gravure : filter_linear_mipmap, repeat_enable;  // ses deux filets, ses signes
uniform vec3 lumiere : source_color = vec3(0.95, 0.81, 0.56);
uniform vec3 vif : source_color = vec3(1.0, 0.95, 0.85);
uniform float force = 1.0;
uniform float tours = 0.05;      // par seconde

void fragment() {
	// Le côté d'un CylinderMesh n'a que la moitié haute de l'image.
	vec2 trace = texture(gravure, vec2(UV.x * 2.0 + TIME * tours * 2.0, UV.y * 2.0)).rg;
	float signes = trace.g;
	float filets = trace.r * (1.0 - signes);
	// L'autre côté de l'anneau, vu de l'intérieur, est plus loin et plus sombre.
	float devant = FRONT_FACING ? 1.0 : 0.35;
	ALBEDO = (vif * signes * 1.1 + lumiere * (filets * 0.8 + 0.06)) * force * devant;
}
