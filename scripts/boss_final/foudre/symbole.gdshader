shader_type spatial;
// Une charge : boule pleine pour 1, anneau vide pour 0. La forme suffit, la couleur la
// répète.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 teinte : source_color = vec3(0.2, 0.6, 1.0);
uniform float creux = 0.0;
const float ECLAT = 0.55; // le blanc au milieu du trait
// Vrai : toujours tournée vers la caméra (en l'air) ; faux : posée à plat.
uniform bool de_face = false;

void vertex() {
	if (de_face) {
		float taille = length(MODEL_MATRIX[0].xyz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * taille,
			INV_VIEW_MATRIX[1] * taille, INV_VIEW_MATRIX[2] * taille, MODEL_MATRIX[3]);
	}
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float net = fwidth(r) + 0.02;
	float plein = 1.0 - smoothstep(0.66 - net, 0.66 + net, r);
	float vide = 1.0 - smoothstep(0.42 - net, 0.42 + net, r);
	float signe = plein * (1.0 - vide * creux);
	// Un halo autour du signe seulement : le milieu de l'anneau reste vraiment vide.
	float halo = pow(clamp(1.0 - r, 0.0, 1.0), 1.5) * (1.0 - vide * creux) * ECLAT;
	float coeur = signe * smoothstep(mix(0.66, 0.16, creux), 0.0, abs(r - mix(0.0, 0.54, creux))) * ECLAT;
	ALBEDO = mix(teinte, vec3(1.0), coeur);
	ALPHA = clamp(signe + halo, 0.0, 1.0);
}
