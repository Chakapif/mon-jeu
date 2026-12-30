shader_type spatial;
// Des signes creusés dans le sol, sous un objet divin (halo_divin.gd). Le creux est sombre sur
// ses bords, l'or luit au fond, et l'usure en efface des morceaux. Entre les signes, on voit
// le sol d'origine.
render_mode blend_mix, depth_draw_never, shadows_disabled;

uniform sampler2D signes : filter_linear_mipmap, repeat_enable;  // rouge : les filets, vert : les signes
uniform sampler2D usure : filter_linear_mipmap, repeat_enable;
uniform vec3 lumiere : source_color = vec3(1.0, 0.7, 0.28);
uniform float eclat = 1.5;

float creux(vec2 ou) {
	vec2 trait = texture(signes, ou).rg;
	return max(trait.g, trait.r * 0.75);
}

void fragment() {
	vec2 pas = vec2(0.0012, 0.01);
	float ici = creux(UV);
	float large = 0.0;  // le bord émoussé, autour du trait
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.785398;
		large += creux(UV + vec2(cos(a), sin(a)) * pas * 2.2);
	}
	large = max(large / 8.0, ici);
	float grain = texture(usure, UV * vec2(5.0, 0.6)).r;
	float taches = texture(usure, UV * vec2(1.7, 0.25) + 0.37).r;
	float reste = smoothstep(0.28, 0.55, taches * 0.7 + grain * 0.3);  // ce que l'usure a laissé
	float bout = smoothstep(0.0, 0.08, UV.y) * smoothstep(1.0, 0.92, UV.y);

	// La pente du creux prend la lumière du jeu.
	NORMAL_MAP = vec3(0.5 + 0.45 * (creux(UV + vec2(pas.x, 0.0)) - creux(UV - vec2(pas.x, 0.0))),
			0.5 + 0.45 * (creux(UV + vec2(0.0, pas.y)) - creux(UV - vec2(0.0, pas.y))), 1.0);
	NORMAL_MAP_DEPTH = 1.6;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	ALBEDO = mix(vec3(0.035, 0.026, 0.02), vec3(0.16, 0.09, 0.035), ici) * (0.7 + 0.6 * grain);

	// Une braise lente, jamais la même tout autour.
	float souffle = 0.72 + 0.28 * sin(TIME * 0.9 + UV.x * 12.566 + taches * 5.0);
	EMISSION = lumiere * ici * ici * reste * souffle * eclat * (0.55 + 0.9 * grain);
	ALPHA = clamp(large * 0.85 * (0.45 + 0.55 * reste), 0.0, 0.92) * bout;
}
