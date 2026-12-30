// gravure.gdshader — Des lettres taillées en creux dans une plaque de pierre
// (statue_du_vainqueur.gd). « lettres » : le texte, blanc sur transparent, dessiné une fois
// dans un SubViewport. Le creux est plus sombre, ses bords prennent la lumière par le relief,
// et l'usure de la pierre en mange un peu les arêtes. Rien ne brille, rien ne flotte.
shader_type spatial;
render_mode cull_back;

uniform sampler2D pierre : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D lettres : filter_linear, repeat_disable;
uniform vec3 teinte : source_color = vec3(0.65, 0.62, 0.58);
uniform vec3 creux : source_color = vec3(0.29, 0.27, 0.24);
// Taille de la plaque en mètres, fois les répétitions de la pierre par mètre.
uniform vec2 repetitions = vec2(1.2, 0.4);
uniform float profondeur = 2.0;
uniform float usure = 0.35;

float lettre(vec2 uv) {
	return texture(lettres, uv).a;
}

void fragment() {
	vec2 uv_pierre = UV * repetitions;
	vec3 grain = texture(pierre, uv_pierre).rgb;
	// L'usure : là où la pierre est plus sombre, le creux est moins net.
	float use = 1.0 - usure * (1.0 - grain.r);
	float m = clamp(lettre(UV) * use, 0.0, 1.0);
	vec2 pas = 1.5 / vec2(textureSize(lettres, 0));
	float dx = lettre(UV + vec2(pas.x, 0.0)) - lettre(UV - vec2(pas.x, 0.0));
	float dy = lettre(UV + vec2(0.0, pas.y)) - lettre(UV - vec2(0.0, pas.y));
	vec3 base = grain * teinte;
	ALBEDO = mix(base, base * creux / max(teinte, vec3(0.01)), m);
	vec3 n = texture(relief, uv_pierre).rgb * 2.0 - 1.0;
	n.xy += vec2(dx, -dy) * profondeur * use;
	NORMAL_MAP = normalize(n) * 0.5 + 0.5;
	ROUGHNESS = 0.97;
	AO = 1.0 - 0.55 * m;
	AO_LIGHT_AFFECT = 0.6;
}
