shader_type canvas_item;
// Le noir de la mort : il gagne par les bords, en fumée, puis couvre tout. L'opacité du
// ColorRect dit où il en est ; à 0 rien, à 1 l'écran est vraiment noir.
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;

void fragment() {
	float part = COLOR.a;
	vec2 p = UV * 2.0 - 1.0;
	float fumee = texture(bruit, UV * vec2(0.9, 0.55) + vec2(TIME * 0.015, -TIME * 0.02)).r * 0.6
			+ texture(bruit, UV * vec2(2.1, 1.3) + vec2(-TIME * 0.02, 0.4)).b * 0.4;
	float loin = length(p * vec2(0.85, 0.95)) + (fumee - 0.5) * 0.7;
	float seuil = mix(1.9, -0.75, part);
	COLOR = vec4(vec3(0.012, 0.004, 0.003) * (1.0 - part), smoothstep(seuil, seuil + 0.75, loin));
}
