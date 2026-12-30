shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Une bulle d'air : presque rien au milieu, un bord qui accroche la lumière et tremble.
uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec4 couleur : source_color = vec4(0.75, 0.92, 1.0, 1.0);
uniform float presence : hint_range(0.0, 1.0) = 1.0;
void vertex() {
	VERTEX += NORMAL * 0.05 * sin(TIME * 5.0 + VERTEX.y * 4.0 + VERTEX.x * 3.0);
}
void fragment() {
	float bord = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.6);
	float eau = texture(bruit, UV * vec2(1.0, 0.7) + vec2(TIME * 0.05, -TIME * 0.03)).r;
	float reflet = pow(max(dot(NORMAL, normalize(vec3(-0.45, 0.65, 0.6))), 0.0), 40.0);
	ALBEDO = couleur.rgb * (0.7 + eau * 0.6) + reflet;
	ALPHA = clamp(bord * (0.45 + eau * 0.7) + reflet * 0.8 + 0.03, 0.0, 1.0) * couleur.a * presence;
}
