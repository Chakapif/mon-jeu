// Une étoile par instance : un petit rond fondu, de la même taille à l'écran où qu'elle soit,
// jamais plus fin que ce qu'il peut dessiner. Même méthode que le ciel (semis(), dans
// ambiance_ciel.gdshader). INSTANCE_CUSTOM : son éclat, puis sa teinte, de 0 à 1.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float force = 1.0;
const float TOUR = 3.0;  // en rayons : au-delà, il ne reste rien du fondu

varying vec3 couleur;

void vertex() {
	float eclat = INSTANCE_CUSTOM.x;
	float k = INSTANCE_CUSTOM.y;
	vec3 teinte = k < 0.5 ? mix(vec3(0.68, 0.80, 1.0), vec3(1.0), k * 2.0)
			: mix(vec3(1.0), vec3(1.0, 0.80, 0.58), (k - 0.5) * 2.0);
	couleur = teinte * eclat * force;
	float rayon = 0.62 + 0.55 * eclat;  // en points de l'écran
	vec4 centre = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0));
	// Le carré fait 1 de côté : du milieu au bord, TOUR rayons.
	POSITION = centre + vec4(VERTEX.xy * 2.0 * TOUR * rayon * 2.0 / VIEWPORT_SIZE * centre.w, 0.0, 0.0);
}

void fragment() {
	float ecart = length(UV * 2.0 - 1.0) * TOUR;
	ALBEDO = couleur * exp(-0.5 * ecart * ecart);
}
