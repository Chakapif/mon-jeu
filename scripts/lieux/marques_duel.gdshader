shader_type spatial;
// Ce que ses défaites ont fait de lui, par-dessus son armure (material_overlay) : le fer se
// fend, une braise sourde respire dedans, et ses yeux s'allument. Rien quand « part » vaut 0.
// UV2 : la place du point sur l'armure au repos (x, y en mètres), pour trouver ses yeux.
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform float part : hint_range(0.0, 1.0) = 0.0;
uniform vec3 braise : source_color = vec3(0.62, 0.07, 0.015);  // plus sombre que « s'écarter »
uniform vec2 oeil = vec2(0.036, 1.785);

void vertex() {
	VERTEX += NORMAL * 0.003;
}

void fragment() {
	float n = texture(bruit, UV * 5.0).r;
	float fente = smoothstep(0.035, 0.0, abs(n - 0.5)) + 0.25 * smoothstep(0.11, 0.0, abs(n - 0.5));
	float gagne = smoothstep(0.75 - part * 0.6, 0.85 - part * 0.6, texture(bruit, UV * 1.3 + 0.37).r);
	float souffle = 0.7 + 0.3 * sin(TIME * 1.7);
	vec2 ecart = (vec2(abs(UV2.x), UV2.y) - oeil) * vec2(1.0, 2.2);
	float yeux = smoothstep(0.026, 0.004, length(ecart)) * smoothstep(0.3, 1.0, part);
	ALBEDO = braise * fente * gagne * souffle * step(0.01, part) * 2.2 + vec3(1.0, 0.24, 0.05) * yeux * 2.5;
}
