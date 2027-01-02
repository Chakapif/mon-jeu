shader_type spatial;
// La pierre du château, posée sur le monde (triplanaire) : la même matière pour toutes les
// pièces, sans raccord de l'une à l'autre. Essai de galerie, rien en jeu.
// Contre l'effet de papier peint : l'image est lue deux fois, à deux tailles et décalée, et un
// bruit très large mêle les deux ; un autre bruit large fait varier la teinte et l'usure.
// Un peu de mousse au pied des murs et sur ce qui regarde le ciel, près du sol.
// Les couleurs de points des modèles (ombre des creux, coulures, mousse dessinée) multiplient tout.

uniform sampler2D couleur : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// Le relief porte aussi l'occlusion (bleu) et la rugosité (alpha) : deux images par matière.
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 metres_image = vec2(2.5, 2.5);  // largeur, hauteur couvertes par une image
uniform float melange_m = 9.0;       // la taille des plaques où l'une ou l'autre lecture domine
uniform float teinte_m = 23.0;       // la taille des variations de teinte
uniform vec3 teinte_froide : source_color = vec3(0.86, 0.88, 0.92);
uniform vec3 teinte_chaude : source_color = vec3(1.0, 0.96, 0.9);
uniform float force_relief = 1.0;
uniform vec3 mousse : source_color = vec3(0.23, 0.27, 0.15);
uniform float mousse_haut_m = 1.1;   // au-dessus de « sol_y »
uniform float mousse_part : hint_range(0.0, 1.0) = 0.55;
uniform bool couleurs_des_points = true;

varying vec3 ici;
varying vec3 normale_monde;
varying float sol_y;  // le pied de la pièce

float alea(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float bruit(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(alea(i), alea(i + vec2(1, 0)), f.x), mix(alea(i + vec2(0, 1)), alea(i + vec2(1, 1)), f.x), f.y);
}
float bruit3(vec3 p) { return bruit(p.xz + p.y * 0.37) * 0.5 + bruit(p.xy * 1.13 + 7.1) * 0.5; }

void vertex() {
	ici = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale_monde = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	sol_y = MODEL_MATRIX[3].y;
}

// Une lecture triplanaire : couleur, relief (dans le repère du monde), occlusion et rugosité.
// L'image est lue à l'endroit (le haut de l'image vers le ciel), sinon le relief serait éclairé à l'envers.
vec3 normale(vec4 t) {
	vec2 xy = t.rg * 2.0 - 1.0;
	return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
}
void lire(vec3 p, vec3 n, vec3 poids, out vec3 c, out vec3 nm, out vec2 a) {
	float sx = n.x < 0.0 ? -1.0 : 1.0;
	float sz = n.z < 0.0 ? -1.0 : 1.0;
	vec2 ux = vec2(p.z * sx, -p.y), uy = p.xz, uz = vec2(-p.x * sz, -p.y);
	c = texture(couleur, ux).rgb * poids.x + texture(couleur, uy).rgb * poids.y + texture(couleur, uz).rgb * poids.z;
	vec4 rx = texture(relief, ux), ry = texture(relief, uy), rz = texture(relief, uz);
	a = rx.ba * poids.x + ry.ba * poids.y + rz.ba * poids.z;
	// Les reliefs, chacun tourné dans le plan de sa face (« whiteout »).
	vec3 tx = normale(rx), ty = normale(ry), tz = normale(rz);
	tx = vec3(vec2(tx.x * sx, tx.y) * force_relief + n.zy, tx.z * n.x);
	ty = vec3(vec2(ty.x, -ty.y) * force_relief + n.xz, ty.z * n.y);
	tz = vec3(vec2(-tz.x * sz, tz.y) * force_relief + n.xy, tz.z * n.z);
	nm = normalize(tx.zyx * poids.x + ty.xzy * poids.y + tz.xyz * poids.z);
}

void fragment() {
	vec3 n = normalize(normale_monde);
	vec3 poids = pow(abs(n), vec3(4.0));
	poids /= poids.x + poids.y + poids.z;
	vec3 taille = vec3(metres_image.x, metres_image.y, metres_image.x);
	vec3 p1 = ici / taille;
	vec3 p2 = ici / (taille * 1.37) + vec3(0.31, 0.57, 0.83);
	vec3 c1, n1, c2, n2;
	vec2 a1, a2;
	lire(p1, n, poids, c1, n1, a1);
	lire(p2, n, poids, c2, n2, a2);
	float m = smoothstep(0.35, 0.65, bruit3(ici / melange_m));
	vec3 c = mix(c1, c2, m);
	vec2 a = mix(a1, a2, m);
	vec3 nw = normalize(mix(n1, n2, m));
	float t = bruit3(ici / teinte_m + 3.3);
	c *= mix(teinte_froide, teinte_chaude, t) * (0.88 + 0.24 * bruit3(ici / (teinte_m * 0.31)));
	// La mousse : au pied, dans les creux (occlusion), et un peu sur le dessus des pierres basses.
	float pied = 1.0 - smoothstep(0.0, mousse_haut_m, ici.y - sol_y + (bruit3(ici * 0.9) - 0.5) * 0.8);
	float creux = 1.0 - a.x;
	float dessus = smoothstep(0.3, 0.9, n.y) * (1.0 - smoothstep(0.0, mousse_haut_m * 2.5, ici.y - sol_y));
	float part = clamp((pied * (0.45 + creux * 1.6) + dessus * 0.5) * mousse_part * (0.4 + bruit3(ici * 1.7) * 1.2), 0.0, 1.0);
	c = mix(c, mousse * (0.8 + 0.4 * bruit3(ici * 5.0)), part);
	if (couleurs_des_points) {
		c *= COLOR.rgb;
	}
	ALBEDO = c;
	ROUGHNESS = mix(a.y, 1.0, part);
	METALLIC = 0.0;
	SPECULAR = 0.3;
	AO = a.x;
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
