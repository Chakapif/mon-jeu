shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Sol texturé (scripts/ambiance_matieres.gd). Le maillage ne change pas : ses
// couleurs disent déjà où sont l'herbe, la terre, la roche et le sable. Les
// images sont posées depuis le monde, vues de dessus : le relief ne dépasse pas
// 45°, elles ne s'étirent donc presque pas (un vrai mur demanderait trois faces).

uniform sampler2D herbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D terre : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D herbe_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D terre_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roche_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte_herbe = vec3(1.0);
uniform vec3 teinte_terre = vec3(1.0);
uniform vec3 teinte_roche = vec3(1.0);
uniform vec3 teinte_sable = vec3(1.0);
uniform vec3 tailles = vec3(4.0, 4.0, 9.0);  // herbe, terre, roche (m)
uniform float relief = 1.0;
uniform float nuances = 0.5;  // ce qui reste du clair et du sombre d'origine

varying vec3 monde;
varying vec3 normale_monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale_monde = MODEL_NORMAL_MATRIX * NORMAL;
}

vec3 bosses(sampler2D image, vec2 uv) {
	return texture(image, uv).xyz * 2.0 - 1.0;
}

void fragment() {
	vec3 c = COLOR.rgb;
	float somme = max(c.r + c.g + c.b, 0.001);
	float vert = (c.g - c.r) / somme;
	float brun = (c.r - c.b) / somme;
	vec2 p = monde.xz;
	vec2 uv_h = p / tailles.x;
	vec2 uv_t = p / tailles.y;
	vec2 uv_r = p / tailles.z;

	vec3 image_h = texture(herbe, uv_h).rgb;
	// Le grain de l'herbe déchire la limite entre deux sols.
	float grain = (image_h.g - 0.25) * 0.35;
	float part_h = smoothstep(0.05, 0.2, vert + grain);
	float part_r = (1.0 - smoothstep(0.08, 0.24, brun + grain)) * (1.0 - part_h);
	float part_t = 1.0 - part_h - part_r;

	vec3 couleur = vec3(0.0);
	vec3 b = vec3(0.0, 0.0, 0.0);
	if (part_h > 0.01) {
		// La même herbe vue de très loin casse la répétition.
		vec3 large = texture(herbe, uv_h * 0.137).rgb;
		couleur += part_h * image_h * teinte_herbe * (0.45 + 2.2 * large.g);
		b += part_h * bosses(herbe_relief, uv_h);
	}
	if (part_t > 0.01) {
		// Le sable des rives : la même terre, plus claire.
		float sable = smoothstep(0.75, 0.95, somme) * smoothstep(0.02, 0.1, brun);
		couleur += part_t * texture(terre, uv_t).rgb * mix(teinte_terre, teinte_sable, sable);
		b += part_t * bosses(terre_relief, uv_t);
	}
	if (part_r > 0.01) {
		couleur += part_r * texture(roche, uv_r).rgb * teinte_roche;
		b += part_r * bosses(roche_relief, uv_r);
	}
	ALBEDO = couleur * mix(1.0, clamp(somme * 2.0, 0.4, 1.8), nuances);
	ROUGHNESS = 1.0;
	// L'image est posée à plat : sa droite est l'est (x), son haut le nord (-z).
	vec3 n = normalize(normale_monde) + vec3(b.x, 0.0, -b.y) * relief;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
