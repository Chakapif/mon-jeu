// La terre sous une lance qui grésille : des filets bleus dans une lueur déchirée, jamais un rond.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(0.62, 0.74, 1.0);

void vertex() {
	// Avancée vers l'œil sur la ligne du regard : l'herbe et les bosses ne la coupent pas.
	vec3 oeil = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	VERTEX += normalize(oeil - VERTEX) * 0.3;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float gros = texture(bruit, UV * 0.55 + vec2(0.0, TIME * 0.05)).r;
	float fin = texture(bruit, UV * 1.3 - vec2(TIME * 0.09, 0.0)).b;
	// Le bord se déchire : plus loin par endroits, rien à d'autres.
	float loin = length(p) + (gros - 0.5) * 1.3 + (fin - 0.5) * 0.4;
	float reste = smoothstep(0.85, 0.15, loin) * smoothstep(1.0, 0.75, length(p));
	float filet = pow(1.0 - abs(2.0 * texture(bruit, UV * 0.8 + vec2(floor(TIME * 12.0) * 0.137)).r - 1.0), 14.0);
	float bat = 0.65 + 0.35 * fract(sin(floor(TIME * 16.0) * 12.9898) * 43758.5453);
	ALBEDO = teinte * reste * (0.16 + 0.35 * fin * fin + 0.9 * filet) * bat;
}
