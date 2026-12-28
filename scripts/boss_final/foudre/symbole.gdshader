shader_type spatial;
// Une charge : boule pleine pour 1, anneau vide pour 0. La forme suffit, la couleur la
// répète. Éteinte (force 0), elle est grise.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 teinte : source_color = vec3(0.2, 0.6, 1.0);
uniform float creux = 0.0;
// Sa couleur quand il est éteint : assez claire pour lire sa forme sur du noir.
uniform vec3 teinte_eteinte : source_color = vec3(0.45, 0.5, 0.6);
uniform float force : hint_range(0.0, 1.0) = 1.0;
// Le blanc au milieu du trait : 0 sur un fond clair, sinon le signe s'y perd.
uniform float eclat : hint_range(0.0, 1.0) = 0.55;
// Vrai : toujours tournée vers la caméra (en l'air) ; faux : posée à plat ou sur un panneau.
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
	float halo = pow(clamp(1.0 - r, 0.0, 1.0), 1.5) * (1.0 - vide * creux) * eclat * force;
	float coeur = signe * smoothstep(mix(0.66, 0.16, creux), 0.0, abs(r - mix(0.0, 0.54, creux))) * eclat;
	ALBEDO = mix(teinte_eteinte, mix(teinte, vec3(1.0), coeur), force);
	ALPHA = clamp(signe + halo, 0.0, 1.0);
}
