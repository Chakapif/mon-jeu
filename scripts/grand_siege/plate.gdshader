shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Les soldats du fond : une image debout, tournée vers l'œil. Deux triangles au lieu de 165, pour
// la même silhouette à cette distance. L'image (outils/grand_siege/foule_image.py) dit ce qui les
// éclaire : rouge, leur clarté ; vert, ce qu'ils reçoivent de la lune ; bleu, leur contour.

#include "armee.gdshaderinc"

uniform sampler2D image : filter_linear_mipmap, repeat_disable;
uniform float clarte = 0.55;
uniform vec3 lisere : source_color = vec3(0.33, 0.44, 0.6);
uniform vec3 ambiance = vec3(0.13, 0.21, 0.38);
uniform vec3 lune = vec3(0.35, 0.53, 0.98);

varying float dos;

void vertex() {
	vec2 vers;
	vec3 sol = place(INSTANCE_CUSTOM, vers);
	float hasard = INSTANCE_CUSTOM.w;
	float pas = horloge * (5.2 + hasard) + hasard * 40.0;
	float taille = 0.94 + 0.16 * fract(hasard * 53.0);
	vec3 oeil = INV_VIEW_MATRIX[3].xyz - sol;
	vec2 large = normalize(vec2(oeil.z, -oeil.x));
	vec2 p = VERTEX.xy * vec2(1.6, 3.2);
	p.x += sin(horloge * 0.9 + hasard * 60.0) * 0.03 * p.y;
	// Ils marchent, ou lèvent leurs armes : de si loin, leur tas monte et descend.
	p.y += abs(sin(pas)) * 0.07 * marche + coup * (0.75 + 0.25 * fract(hasard * 17.0)) * 0.22 * smoothstep(0.9, 1.5, p.y);
	p *= taille;
	VERTEX = sol + renverse(vec3(large.x * p.x, p.y, large.y * p.x), a_terre(sol.xz, hasard), sol.xz, hasard);
	UV.x = (UV.x + floor(fract(hasard * 211.0) * 3.0)) / 3.0;
	dos = hasard;
}

void fragment() {
	vec4 lu = texture(image, UV);
	// En s'éloignant l'image se moyenne et les bras fondraient : on garde ce qui reste d'eux.
	float mip = max(log2(max(length(dFdx(UV) * vec2(384.0, 256.0)), length(dFdy(UV) * vec2(384.0, 256.0)))), 0.0);
	ALPHA = lu.a * (1.0 + mip * 0.22);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	vec3 matiere = lu.r * vec3(1.06, 1.0, 0.93) * clarte * (0.65 + 0.5 * dos);
	ALBEDO = matiere * (ambiance + lune * lu.g) + lisere * lu.b * 0.10;
}
