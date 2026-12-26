shader_type spatial;
// Barre de vie sur UN seul quad : fond et remplissage sont choisis pixel par
// pixel, ils ne peuvent donc pas glisser l'un par rapport à l'autre.
// Opaque, avec le test de profondeur normal : un mur la masque.
render_mode unshaded, shadows_disabled, fog_disabled, cull_disabled;

uniform float ratio : hint_range(0.0, 1.0) = 1.0;
uniform vec3 couleur_fond : source_color = vec3(0.15, 0.1, 0.1);
uniform vec3 couleur_vie : source_color = vec3(0.78, 0.16, 0.16);

void vertex() {
	// Garde la position du nœud, mais prend l'orientation de la caméra.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	// UV.x va de 0 (gauche) à 1 (droite) : la barre se vide de droite à gauche.
	ALBEDO = UV.x < ratio ? couleur_vie : couleur_fond;
}
