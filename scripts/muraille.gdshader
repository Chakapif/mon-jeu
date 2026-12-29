shader_type spatial;
render_mode specular_disabled;
// Pierre de la muraille (muraille.gd) : les images du château, posées par les coordonnées du
// modèle, en mètres. Couleur des points : r creux, g mousse, b coulures sombres.
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D mousse : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte_mousse = vec3(1.0);
uniform vec2 echelle = vec2(0.333);
uniform vec3 au_loin = vec3(0.5); // ce qu'il reste de sa couleur au loin
uniform vec2 distances = vec2(30.0, 150.0); // m, de la caméra : là où il commence à s'assombrir, là où il a fini
varying vec3 monde;
varying float flanc; // 1 sur les côtés d'un contrefort
void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Le côté étroit d'un contrefort s'éclaire comme le mur : seul au soleil, on croit voir un trait
	// blanc ; seul à l'ombre, une fente noire. Ils sortent tous vers +z, au milieu des pans.
	flanc = step(0.8, abs(NORMAL.x)) * step(abs(VERTEX.x), 1.3) * step(VERTEX.y, 11.2);
	if (flanc > 0.5) { NORMAL = vec3(0.0, 0.0, 1.0); }
}
void fragment() {
	// De larges taches cassent la répétition des pierres.
	float tache = clamp(dot(texture(mousse, monde.xz * 0.045 + monde.y * vec2(0.031, 0.052)).rgb, vec3(5.0)), 0.0, 1.0);
	vec3 c = texture(image, UV * echelle).rgb * mix(0.72, 1.12, tache);
	c *= mix(0.45, 1.0, COLOR.r);
	c *= 1.0 - 0.45 * COLOR.b * (0.4 + 0.6 * tache);
	float m = smoothstep(0.45, 0.95, COLOR.g * (0.55 + tache));
	c *= 1.0 - 0.15 * flanc;
	ALBEDO = mix(c, texture(mousse, monde.xz * 0.45 + monde.y * 0.45).rgb * teinte_mousse, m);
	// En plein soleil devant un ciel noir, une tour lointaine paraît blanche et passe devant tout le reste.
	ALBEDO *= mix(vec3(1.0), au_loin, smoothstep(distances.x, distances.y, length(VERTEX)));
	NORMAL_MAP = texture(relief, UV * echelle).rgb;
	NORMAL_MAP_DEPTH = mix(1.0, 0.6, m);
	ROUGHNESS = 1.0;
}
