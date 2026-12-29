shader_type spatial;
// Le sol du pont des mille sabres : feuilles mortes et boue sur le plat, rocher sur les
// pentes, et tout ce qui touche l'eau est trempé. Mêmes noms que sol_monde.gdshader, dont il prend
// la place (terrain_monde.gd remplit les réglages). Lui n'a pas de reflet : ici, la lune en fait un.
uniform sampler2D masque : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform sampler2D base : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D base_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roche_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float base_taille = 4.0;       // m couverts par une image
uniform float roche_taille = 6.0;
uniform vec4 base_teinte = vec4(1.0);  // rouge, vert, bleu, part de couleur gardée
uniform vec4 roche_teinte = vec4(1.0);
uniform vec2 coin;                     // x, z du bord nord-ouest
uniform float largeur = 64.0;          // m
uniform float niveau_eau = -0.3;       // m, dans le repère du monde
varying vec3 local;
varying vec3 n_local;

void vertex() {
	local = VERTEX;
	n_local = NORMAL;
}

vec3 teinter(vec3 c, vec4 t) {
	return mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, t.w) * t.rgb;
}

void fragment() {
	vec2 p = local.xz;
	vec3 n = normalize(n_local);
	vec4 m = texture(masque, (p - coin) / largeur);
	float g = texture(bruit, p / 23.0).r * 0.6 + texture(bruit, p / 5.3).r * 0.4;
	float raide = smoothstep(0.84, 0.70, n.y + (g - 0.5) * 0.3);
	float r = smoothstep(0.3, 0.7, max(m.g, raide) + (g - 0.5) * 0.4);
	vec3 col = vec3(0.0);
	vec3 rel = vec3(0.0, 0.0, 1.0);
	if (r < 0.98) {
		col = teinter(texture(base, p / base_taille).rgb, base_teinte) * mix(vec3(1.0), vec3(0.75, 0.95, 0.70), m.b);
		rel = texture(base_relief, p / base_taille).xyz * 2.0 - 1.0;
	}
	if (r > 0.02) {
		// Sur une paroi, l'image se lit de côté : vue du dessus, elle s'étirerait.
		vec2 q = mix(p, vec2(abs(n.x) > abs(n.z) ? local.z : local.x, -local.y), step(0.75, 1.0 - n.y + 0.35)) / roche_taille;
		col = mix(col, teinter(texture(roche, q).rgb, roche_teinte), r);
		rel = mix(rel, texture(roche_relief, q).xyz * 2.0 - 1.0, r);
	}
	col *= 0.75 + 0.5 * texture(bruit, p / 61.0).r;
	float trempe = max(m.r * 0.8, smoothstep(niveau_eau + 0.35, niveau_eau + 0.02, local.y + (g - 0.5) * 0.25));
	ALBEDO = col * mix(1.0, 0.5, trempe);
	ROUGHNESS = mix(0.82, 0.42, trempe);
	SPECULAR = mix(0.30, 0.45, trempe);
	vec3 relief_n = normalize(n + vec3(rel.x, 0.0, -rel.y) * mix(1.0, 0.6, trempe));
	NORMAL = normalize((VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * relief_n, 0.0)).xyz);
}
