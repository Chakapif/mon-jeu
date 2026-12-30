shader_type spatial;
// Fer forgé de la porte de guerre (porte_de_guerre.gd) : gris froid, usé et clair sur les arêtes, sombre sur
// les côtés, pour que chaque barreau se détache de ce qui est derrière lui.
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(0.36, 0.38, 0.385);
uniform vec3 arete : source_color = vec3(0.54, 0.56, 0.565);
uniform vec3 rouille : source_color = vec3(0.36, 0.24, 0.17);
uniform float milieu = 0.09;      // la clarté moyenne de l'image : elle est presque unie, on ne garde que ses écarts
uniform float marques : hint_range(0.0, 20.0) = 5.0;
uniform float part_rouille : hint_range(0.0, 1.0) = 0.25;
uniform float cotes : hint_range(0.0, 1.0) = 0.45;    // ce qu'il reste de clarté sur les côtés d'un barreau
uniform float neutre : hint_range(0.0, 1.0) = 0.75;   // le feu réchauffe la pierre et le bois ; le fer reste gris
uniform float metal : hint_range(0.0, 1.0) = 0.3;
uniform float rugueux : hint_range(0.0, 1.0) = 0.48;
varying vec3 normale;
void vertex() { normale = NORMAL; }
void fragment() {
	vec3 n = abs(normalize(normale));
	float usee = smoothstep(0.06, 0.25, 1.0 - max(n.x, max(n.y, n.z)));  // les arêtes cassées sont en biais
	float coups = (texture(image, UV).r - milieu) * marques;
	float taches = (texture(image, UV * 0.13 + 0.37).r - milieu) * marques * 1.6;
	vec3 c = teinte * clamp(1.0 + coups + taches, 0.55, 1.45);
	c = mix(c, rouille, part_rouille * smoothstep(0.05, 0.3, -taches) * (1.0 - usee));
	c = mix(c, arete, usee * 0.8);
	ALBEDO = c * mix(cotes, 1.0, max(n.z, usee));
	NORMAL_MAP = texture(relief, UV).rgb;
	METALLIC = metal;
	ROUGHNESS = mix(rugueux, rugueux * 0.7, usee);
}
void light() {
	vec3 lumiere = mix(LIGHT_COLOR, vec3(dot(LIGHT_COLOR, vec3(0.35, 0.5, 0.15))), neutre) * ATTENUATION;
	float face = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += lumiere * face / PI * (1.0 - METALLIC);
	vec3 h = normalize(VIEW + LIGHT);
	float dur = exp2(10.0 * (1.0 - ROUGHNESS));
	SPECULAR_LIGHT += lumiere * face * pow(clamp(dot(NORMAL, h), 0.0, 1.0), dur) * (dur + 8.0) * 0.04 * mix(0.06, 0.55, METALLIC) * SPECULAR_AMOUNT;
}
