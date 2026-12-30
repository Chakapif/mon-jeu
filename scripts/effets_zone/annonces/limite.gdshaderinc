// Une arène ronde, une île : au-delà de son bord, rien ne se dessine, et le bord de la zone
// longe le sien. Elle ne bouge pas quand la zone suit le joueur.

uniform vec4 limite = vec4(0.0, 0.0, 0.0, -1.0);  // son milieu dans le monde, et son rayon ; négatif : aucune

// Mètres jusqu'à elle ; négatif au-delà.
float avant_la_limite(vec3 monde) {
	return limite.w < 0.0 ? 1e6 : limite.w - distance(monde, limite.xyz);
}

// 1 dedans, 0 au-delà.
float dans_la_limite(vec3 monde) {
	return step(0.0, avant_la_limite(monde));
}
