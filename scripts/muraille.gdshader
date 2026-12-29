shader_type spatial;
render_mode specular_disabled;
// Pierre de la muraille (muraille.gd) : les images du château, posées par les coordonnées du
// modèle, en mètres. Couleur des points : r creux, g mousse, b coulures sombres.
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D mousse : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte_mousse = vec3(1.0);
uniform vec2 echelle = vec2(0.333);
varying vec3 monde;
varying float flanc; // 1 sur les côtés d'un contrefort
void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Seul ce côté étroit prend le soleil quand le mur est à l'ombre : en pleine lumière, on croit
	// voir une fente. Les contreforts sont au milieu des pans ; les tours sont plus larges.
	flanc = step(0.8, abs(NORMAL.x)) * step(abs(VERTEX.x), 1.3) * step(VERTEX.y, 11.2);
}
void fragment() {
	// De larges taches cassent la répétition des pierres.
	float tache = clamp(dot(texture(mousse, monde.xz * 0.045 + monde.y * vec2(0.031, 0.052)).rgb, vec3(5.0)), 0.0, 1.0);
	vec3 c = texture(image, UV * echelle).rgb * mix(0.72, 1.12, tache);
	c *= mix(0.45, 1.0, COLOR.r);
	c *= 1.0 - 0.45 * COLOR.b * (0.4 + 0.6 * tache);
	float m = smoothstep(0.45, 0.95, COLOR.g * (0.55 + tache));
	c *= 1.0 - 0.6 * flanc;
	ALBEDO = mix(c, texture(mousse, monde.xz * 0.45 + monde.y * 0.45).rgb * teinte_mousse, m);
	NORMAL_MAP = texture(relief, UV * echelle).rgb;
	NORMAL_MAP_DEPTH = mix(1.0, 0.6, m);
	ROUGHNESS = 1.0;
}
