// La fente de la ligne de sable : noire au milieu, une braise déchirée sur les deux bords.
// UV.x : en travers, de 0 à 1.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 lisere : source_color = vec3(0.85, 0.34, 0.11);
uniform vec3 lisere_vif : source_color = vec3(1.0, 0.54, 0.23);
uniform vec3 fond : source_color = vec3(0.012, 0.007, 0.003);

varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = texture(bruit, monde.xz * 0.31).r;
	float bord = abs(UV.x * 2.0 - 1.0) + (n - 0.5) * 0.5;
	float braise = smoothstep(0.45, 0.85, bord);
	float vif = smoothstep(0.4, 0.7, texture(bruit, monde.xz * 0.13 + vec2(TIME * 0.05, 0.0)).r);
	ALBEDO = mix(fond, mix(lisere, lisere_vif, vif), braise);
}
