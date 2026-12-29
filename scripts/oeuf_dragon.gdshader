shader_type spatial;
// Une coquille d'écailles sombres, qui s'éclaire de l'intérieur en chauffant.
uniform sampler2D ecailles : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 creux : source_color = vec3(0.03, 0.04, 0.035);
uniform vec3 dos : source_color = vec3(0.17, 0.2, 0.15);
uniform vec3 braise : source_color = vec3(0.75, 0.2, 0.05);
uniform float chaleur : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float e = texture(ecailles, UV).r;
	ALBEDO = mix(creux, dos, smoothstep(0.1, 0.75, e));
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 1.6;
	ROUGHNESS = mix(0.9, 0.42, e);
	SPECULAR = 0.45;
	float pouls = 0.8 + 0.2 * sin(TIME * (2.0 + 5.0 * chaleur));
	EMISSION = braise * (1.0 - smoothstep(0.0, 0.3, e)) * chaleur * chaleur * 2.4 * pouls;
}
