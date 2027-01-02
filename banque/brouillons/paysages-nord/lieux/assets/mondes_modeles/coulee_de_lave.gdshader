shader_type spatial;
render_mode diffuse_burley, shadows_disabled;
// Une coulée : croûte noire en relief, fissures en fusion. Deux copies de l'image glissent l'une
// sur l'autre, sans saut. UV en mètres, y dans le sens du courant.
uniform sampler2D croute : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D croute_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D croute_hauteur : filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float motif = 9.0;
uniform float chaleur = 0.33;   // part du sol encore en fusion
uniform float eclat = 2.1;
uniform float vitesse = 0.05;

vec3 four(float t) {  // couleur d'un corps chaud : rouge sombre, orange, jaune pâle
	return vec3(smoothstep(0.0, 0.45, t), smoothstep(0.28, 1.0, t) * 0.62, smoothstep(0.75, 1.3, t) * 0.32) * t;
}

void fragment() {
	vec2 p = UV / motif;
	vec2 cours = vec2(0.0, vitesse);
	vec2 pli = (texture(bruit, p * 0.21 + TIME * cours * 0.1).rg - 0.5) * 0.35;
	float a = fract(TIME * 0.06), b = fract(TIME * 0.06 + 0.5), m = abs(a - 0.5) * 2.0;
	vec2 pa = p + pli - cours * a * 6.0, pb = p + pli + vec2(0.37, 0.61) - cours * b * 6.0;
	float h = mix(texture(croute_hauteur, pa).r, texture(croute_hauteur, pb).r, m);
	float zone = texture(bruit, p * 0.13 + pli * 0.4).r;
	float vif = smoothstep(chaleur + 0.12, chaleur - 0.22, h + (zone - 0.5) * 0.9);
	vif *= 0.75 + 0.25 * texture(bruit, p * 1.7 - TIME * 0.03).g;
	NORMAL_MAP = mix(texture(croute_relief, pa).xyz, texture(croute_relief, pb).xyz, m);
	NORMAL_MAP_DEPTH = 1.4 * (1.0 - vif);
	ALBEDO = mix(texture(croute, pa).rgb, texture(croute, pb).rgb, m) * (1.0 - vif);
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	EMISSION = four(vif * 1.15) * eclat;
}
