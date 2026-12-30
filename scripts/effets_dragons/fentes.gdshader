// La roche de Cethiel s'ouvre : la braise paraît dans un réseau de fentes, par-dessus sa peau.
// Marche sur n'importe quel modèle : les fentes sont posées selon la forme, pas ses textures.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 braise : source_color = vec3(0.82, 0.34, 0.11);
uniform vec3 vive : source_color = vec3(1.0, 0.7, 0.28);
uniform float ouverte = 0.0;  // de 0 à 1
uniform float serre = 0.17;   // plus grand : des fentes plus rapprochées

varying vec3 place;
varying vec3 face;

void vertex() {
	place = VERTEX * length(MODEL_MATRIX[0].xyz);
	face = pow(abs(NORMAL), vec3(6.0));
	face /= max(face.x + face.y + face.z, 0.001);
}

vec4 lire(vec3 p) {
	return texture(bruit, p.zy) * face.x + texture(bruit, p.xz) * face.y + texture(bruit, p.xy) * face.z;
}

void fragment() {
	vec4 large = lire(place * 0.31);
	float fente = lire(place * serre + 0.05 * large.r).g + 0.12 * (large.b - 0.45);
	// Elles s'ouvrent une par une, puis battent comme un feu qu'on souffle.
	float gagne = smoothstep(0.95 - ouverte, 1.15 - ouverte, large.r + 0.25);
	float coeur = exp(-max(fente, 0.0) * mix(60.0, 20.0, ouverte)) * gagne;
	float halo = exp(-max(fente, 0.0) * 6.0) * gagne * 0.22;
	float bat = 0.8 + 0.3 * sin(TIME * 5.0 + large.r * 14.0);
	ALBEDO = (mix(braise, vive, coeur * coeur) * coeur * 1.6 + braise * halo) * bat * ouverte;
}
