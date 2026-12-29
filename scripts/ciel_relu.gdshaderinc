// Pour un dessin du monde qui relit l'écran (hint_screen_texture). Dans le rendu
// « compatibilité », le ciel n'est dessiné qu'après cette copie : à sa place, elle est d'un
// noir pur. Là, le dessin s'efface et laisse voir le vrai ciel, sans quoi il y poserait une
// tache noire. Multiplier ALPHA par le résultat.
float hors_du_ciel(vec3 relu) {
	return smoothstep(0.0, 0.004, max(relu.r, max(relu.g, relu.b)));
}
