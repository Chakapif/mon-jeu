shader_type spatial;
render_mode diffuse_lambert, cull_back;
// La terre battue de la cour : traces de bottes, ornières, brins de paille et flaques. Une seule nappe
// posée sur le sol de la carte, sans collision. Les images viennent d'outils/chateau_nord/sol_images.py.
uniform sampler2D terre : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D masque : filter_linear_mipmap, repeat_disable; // eau, passage, paille, terre
uniform sampler2D pas : filter_linear_mipmap_anisotropic, repeat_enable; // relief en x et y, creux
uniform sampler2D brindilles : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // opacité = hauteur du brin
uniform vec4 place = vec4(90.0, 0.0, 68.0, 68.0); // milieu x et z, côtés (m), dans le monde
uniform vec3 teinte : source_color = vec3(0.70, 0.66, 0.62);
uniform vec3 teinte_paille : source_color = vec3(0.72, 0.69, 0.64);
uniform vec3 boue : source_color = vec3(0.25, 0.22, 0.18); // l'eau trouble, là où elle est profonde
uniform vec3 ciel : source_color = vec3(0.265, 0.25, 0.28); // ce que l'eau renvoie, vue de loin : le ciel violet, grisé
uniform float traces = 1.0;  // force des traces de pas
uniform float eau = 1.0;     // 0 : cour sèche
varying vec2 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	// De loin, un rien plus près de l'œil : les deux sols ne scintillent pas l'un dans l'autre.
	vec4 vue = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vue.xyz *= 1.0 - 0.0006 * smoothstep(30.0, 120.0, length(vue.xyz));
	POSITION = PROJECTION_MATRIX * vue;
}

void fragment() {
	vec4 m = texture(masque, (monde - place.xy) / place.zw + 0.5);
	vec3 a = texture(terre, monde / 3.0).rgb;
	// La même image, plus grande et tournée : la répétition ne se voit plus.
	vec3 b = texture(terre, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * monde / 7.3).rgb;
	float haut = dot(a, vec3(0.5));
	if (m.a < 0.35 + (haut - 0.35) * 0.6) {
		discard;
	}
	vec3 n = texture(relief, monde / 3.0).xyz * 2.0 - 1.0;
	vec3 p = texture(pas, monde / 5.0).rgb;
	float marque = m.g * traces;
	vec3 col = mix(a, b, 0.45) * teinte * mix(0.92, 1.10, m.g);
	col *= 1.0 - 0.42 * p.b * marque;
	n.xy += (p.rg * 2.0 - 1.0) * marque * 1.4;
	// La paille : beaucoup de brins au milieu du tas, seulement ceux du dessus au bord.
	vec4 brin = texture(brindilles, monde / 0.8);
	float brins = smoothstep(0.0, 0.12, brin.a - 1.02 + m.b * 0.95);
	col = mix(col, brin.rgb * teinte_paille, brins);
	// L'eau remplit d'abord les creux ; autour, la terre reste sombre et mouillée.
	float niveau = m.r * eau - (haut - 0.35) * 0.9 + p.b * marque * 0.20;
	float mouille = smoothstep(0.18, 0.50, niveau);
	float flaque = smoothstep(0.50, 0.60, niveau);
	float fond = smoothstep(0.55, 1.0, niveau);
	col *= 1.0 - 0.38 * mouille;
	float rasant = pow(1.0 - clamp(dot(VIEW, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz), 0.0, 1.0), 3.0);
	// On devine la terre au fond, de moins en moins vers le milieu et vue de loin.
	col = mix(col, mix(mix(col, boue, 0.15 + 0.38 * fond), ciel, 0.55 * rasant), flaque);
	ALBEDO = col;
	SPECULAR = mix(0.25, 0.5, flaque);
	ROUGHNESS = mix(mix(0.95, 0.55, mouille), 0.09, flaque);
	vec3 droit = normalize(vec3(n.x, 1.0, -n.y) * vec3(1.0 - flaque, 1.0, 1.0 - flaque));
	NORMAL = normalize((VIEW_MATRIX * vec4(droit, 0.0)).xyz);
}
