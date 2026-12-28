// L'effondrement : une boule parfaitement noire, parcourue de veines violettes, et tout
// contre elle un anneau violet qui tourne. Un carré face à la caméra.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);
uniform float taille = 1.0;     // rayon du noir, en mètres
uniform float force = 0.0;      // 0 à 1 : il se charge
uniform float eclat = 0.0;      // le point de lumière du coup
const float LARGE = 2.0;        // rayon du carré, en rayons du noir

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX = vec3((UV * 2.0 - 1.0) * vec2(1.0, -1.0) * max(taille, eclat * 2.2) * LARGE, 0.0);
}

// Des filets sur la boule : là où le bruit passe par son milieu.
float veines(vec2 p) {
	float tord = texture(bruit, p * 0.6 + 0.3).r - 0.5;
	float ecart = abs(texture(bruit, p + tord * 0.25).r - 0.5);
	return exp(-ecart * 60.0) + 0.25 * exp(-ecart * 15.0);
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * LARGE;
	float r = length(p);
	float angle = atan(p.y, p.x);
	float fil = max(fwidth(r), 0.01);
	float noir = (1.0 - smoothstep(1.0 - fil, 1.0, r)) * (1.0 - step(0.001, eclat));
	// La boule est ronde : ses veines se serrent vers le bord, tournent, et y brillent plus.
	float creux = sqrt(max(1.0 - r * r, 0.0));
	float tour = TIME * mix(0.1, 0.3, force);
	vec2 lu = mat2(vec2(cos(tour), sin(tour)), vec2(-sin(tour), cos(tour))) * p / (0.55 + creux);
	float reseau = veines(lu * 0.21) + 0.55 * veines(lu * 0.4 + 0.5);
	vec3 lumiere = magie * reseau * noir * (0.3 + 0.7 * force) * mix(1.15, 0.35, creux);
	// Un liseré violet au ras du noir, vers le dedans : elle a du volume.
	lumiere += magie * noir * pow(1.0 - creux, 3.0) * 0.7;
	// L'anneau : un trait net, plus vif d'un côté, qui fait le tour.
	float vif = 0.6 + 1.2 * pow(0.5 + 0.5 * cos(angle - TIME * mix(2.5, 7.0, force)), 3.0);
	float brin = textureLod(bruit, vec2(angle / TAU * 3.0 - TIME * 0.4, r * 0.3), 1.0).b;
	float anneau = exp(-abs(r - 1.03) * 34.0) * vif + exp(-max(r - 1.0, 0.0) * 5.0) * 0.5 * step(1.0, r) * (0.4 + brin);
	// Un second, couché, qui passe derrière puis devant.
	vec2 q = vec2(p.x, p.y * 4.2 + p.x * 0.7);
	float couche = exp(-abs(length(q) - 1.6) * 9.0) * mix(0.25, 1.2, brin) * mix(1.0 - noir, 1.0, step(0.0, q.y));
	lumiere += mix(magie, vec3(1.0), 0.18) * anneau * (0.8 + 0.6 * force) + magie * couche * (0.5 + 0.6 * force);
	lumiere *= 1.0 - smoothstep(LARGE * 0.7, LARGE, r);
	// Le coup : la boule n'est plus là, il n'en reste qu'un éclat.
	lumiere = eclat > 0.001 ? mix(magie, vec3(1.0), 0.6 * exp(-r * 3.0)) * exp(-r * 2.4) * 2.4 * eclat : lumiere;
	ALBEDO = lumiere * (step(0.001, taille) + step(0.001, eclat));
	ALPHA = noir * step(0.001, taille);
}
