// Un filet de vent : de la poussière pâle qui file le long d'un ruban, effilée des deux bouts.
// UV.x : le long ; UV.y : en travers ; UV2.x : le numéro du ruban.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(0.7);
uniform float opacite = 0.5;

void fragment() {
	float grain = texture(bruit, vec2(UV.x * 0.5 - TIME * 1.3, UV.y * 0.08 + UV2.x * 0.37)).b;
	float trou = texture(bruit, vec2(UV.x * 0.2 - TIME * 0.5, UV2.x * 0.61)).b;
	float travers = 1.0 - abs(UV.y * 2.0 - 1.0);
	ALBEDO = couleur;
	ALPHA = opacite * travers * sin(PI * UV.x) * smoothstep(0.3, 0.75, grain) * smoothstep(0.35, 0.6, trou);
}
