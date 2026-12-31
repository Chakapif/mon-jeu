shader_type spatial;
// La peau de la vieille bête : son image, un grain de cuir pour la voir de près (elle est
// quatre fois plus grande que nature), et ce qui a poussé dessus. vieillir.py a mis dans
// chaque sommet sa place au repos (UV2, en mètres) et la part de la mousse (COLOR.r) :
// rien ne glisse quand elle marche.
render_mode diffuse_lambert;
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cuir : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lichen : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float ech_cuir = 17.0;
uniform float force_cuir = 0.7;
uniform vec3 teinte : source_color = vec3(1.0);
uniform vec3 teinte_mousse : source_color = vec3(0.19, 0.2, 0.12);
void fragment() {
	vec3 peau = texture(image, UV).rgb * teinte;
	// Trois tailles de la même image de lichen : les grandes plaques, les touffes, les taches.
	float plaques = dot(texture(lichen, UV2 * 0.21).rgb, vec3(0.333)) * 5.0;
	float touffes = min(dot(texture(lichen, UV2 * 1.3 + 0.37).rgb, vec3(0.333)) * 5.0, 1.6);
	vec3 taches = texture(lichen, UV2 * 0.62 + 0.71).rgb;
	float prise = COLOR.r;
	float mousse = smoothstep(0.55, 1.15, prise + 0.45 * plaques + 0.25 * touffes - 0.25) * step(0.01, prise);
	float seche = smoothstep(0.10, 0.24, dot(taches, vec3(0.333))) * smoothstep(0.15, 0.7, prise);
	vec3 c = mix(peau, teinte_mousse * (0.55 + 0.6 * touffes), mousse * 0.9);
	ALBEDO = mix(c, taches * 0.8, seche * 0.75);
	vec2 grain = (texture(cuir, UV * ech_cuir).xy - 0.5) * force_cuir * (1.0 - 0.7 * mousse);
	NORMAL_MAP = vec3(clamp(texture(relief, UV).xy + grain, 0.0, 1.0), 1.0);
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = 0.93;
	SPECULAR = 0.25;
}
