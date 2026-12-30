// Ce que la sphère noire avale : tout file vers son milieu en tournant. Partagé par le corps
// du Sorcier, son contour et les morceaux de son armure.
uniform float avale = 0.0;        // 0 : rien ; 1 : il ne reste rien
uniform vec3 foyer = vec3(0.0);   // le milieu de la sphère, dans le repère du corps

vec3 vers_le_foyer(vec3 ici, float pris) {
	float a = pris * pris * 3.5;
	vec3 d = ici - foyer;
	d.xz = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * d.xz;
	return foyer + d * (1.0 - pris);
}

// Le corps, qui n'est plus que du vide : il s'étire, le plus près d'abord, après l'armure.
vec3 etirer(vec3 ici) {
	return vers_le_foyer(ici, smoothstep(0.0, 1.0, (avale - 0.4 - 0.25 * clamp(length(ici - foyer) / 1.3, 0.0, 1.0)) / 0.35));
}
