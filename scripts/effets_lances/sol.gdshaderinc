// Ce que partagent les sols des objets lancés (sol_*.gdshader). Le maillage suit le
// relief (scripts/beaux_sorts/sol.gd). UV : mètres depuis le centre ; COLOR.a : 0 là
// où un mur coupe la zone. Éclairés comme le terrain : la nuit, ils sont sombres.
uniform sampler2D nuages : filter_linear_mipmap, repeat_enable;
uniform float rayon = 5.0;   // bord exact de la zone, en mètres
uniform float age = 0.0;
uniform float hasard = 0.0;  // deux effets côte à côte ne se ressemblent pas

varying vec3 haut;

// Rapproché de la caméra le long du regard : l'image ne bouge pas, et les bosses
// du terrain ne passent plus au travers.
vec3 poser(vec3 point, mat4 vers_la_vue) {
	return (vers_la_vue * vec4(point, 1.0)).xyz * 0.985;
}

float nuage(vec2 metres) {
	return texture(nuages, metres + hasard).r;
}

// Un grain qui fait le tour du centre, sans couture. combien : un nombre entier.
float autour(vec2 metres, float combien, float loin) {
	return textureLod(nuages, vec2(atan(metres.y, metres.x) / TAU * combien, loin + hasard), 0.0).r;
}

float crete(float n) {
	return 1.0 - abs(n * 2.0 - 1.0);
}

// Court du centre au bord (0 à 1) : vif au départ, puis il freine.
float course(float duree) {
	float k = 1.0 - clamp(age / duree, 0.0, 1.0);
	return 1.0 - k * k;
}
