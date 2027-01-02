shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// Une cascade de grotte : des filets d'eau pâle qui tombent, déchirés sur les bords, noyés de
// brume au pied. Le panneau tourne sur son axe pour rester face à l'œil.
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(0.55, 0.74, 0.88);
uniform float vitesse = 0.55;

void vertex() {
	vec3 vers = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	vec3 cote = normalize(vec3(vers.z, 0.0, -vers.x));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(MODEL_MATRIX[3].xyz + cote * VERTEX.x + vec3(0.0, VERTEX.y, 0.0), 1.0)).xyz;
}

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float chute = pow(UV.y, 0.7);  // l'eau accélère : les filets s'étirent vers le bas
	float a = texture(bruit, vec2(UV.x * 1.6, chute * 0.5 - TIME * vitesse)).r;
	float b = texture(bruit, vec2(UV.x * 4.3 + 0.3, chute * 0.9 - TIME * vitesse * 1.4)).g;
	float filets = smoothstep(0.42, 0.75, a * 0.6 + b * 0.55);
	float pied = smoothstep(0.75, 1.0, UV.y);
	float bords = 1.0 - smoothstep(0.45 + 0.35 * UV.y, 0.8 + 0.2 * UV.y, x + (a - 0.5) * 0.5);
	ALBEDO = couleur * mix(0.45, 1.0, filets);
	ALPHA = bords * mix(0.18 + 0.6 * filets, 0.35, pied) * smoothstep(0.0, 0.06, UV.y) * (1.0 - smoothstep(0.93, 1.0, UV.y));
}
