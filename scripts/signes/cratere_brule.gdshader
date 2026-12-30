shader_type spatial;
// Le fond d'un cratère : terre calcinée, cendre au bord, et la braise qui couve dans les
// creux avant de s'éteindre. Mêmes réglages que cratere.gdshader, sans ses dessins de lave.
// UV : 0,5 au centre. chaleur et presence : de 1 à 0.
render_mode cull_disabled, shadows_disabled, specular_disabled;

uniform sampler2D roche : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float chaleur : hint_range(0.0, 1.0) = 1.0;
uniform float presence : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 pierre = texture(roche, UV * 3.0).rgb;
	float gros = texture(bruit, UV * 0.8 + 0.13).r;
	float fin = texture(bruit, UV * 3.1).b;
	float loin = length(p);
	// Des giclées de terre partent du centre : le bord n'est jamais rond.
	float angle = atan(p.y, p.x);
	float rayons = texture(bruit, vec2(angle * 0.80, loin * 0.12 + 0.4)).r;
	float bord = loin + (rayons - 0.5) * 0.42 + (gros - 0.5) * 0.22;
	float brule = 1.0 - smoothstep(0.22, 0.86, bord);
	vec3 terre = mix(pierre * vec3(0.60, 0.50, 0.42), vec3(0.022, 0.018, 0.016) + pierre * 0.05, brule);
	float cendre = smoothstep(0.35, 0.6, bord) * (1.0 - smoothstep(0.6, 0.85, bord)) * smoothstep(0.45, 0.75, fin);
	ALBEDO = mix(terre, vec3(0.30, 0.29, 0.28), cendre * 0.55) * (0.75 + 0.5 * fin);
	ROUGHNESS = 1.0;
	float creux = smoothstep(0.60, 0.30, gros * 0.55 + fin * 0.45);
	float couve = creux * (1.0 - smoothstep(0.10, 0.62, bord)) * smoothstep(0.0, 0.6, chaleur * 1.5 - (1.0 - creux) * 0.5);
	float souffle = 0.75 + 0.25 * sin(TIME * 1.7 + gros * 12.0);
	EMISSION = vec3(1.0, 0.26, 0.04) * couve * chaleur * 2.4 * souffle + vec3(1.0, 0.7, 0.35) * pow(couve, 4.0) * chaleur * 1.6;
	ALPHA = presence * (1.0 - smoothstep(0.74, 1.0, bord));
}
