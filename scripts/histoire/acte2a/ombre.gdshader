shader_type spatial;
// Une ombre qui passe (quête 8) : un corps presque noir, un bord pâle, qu'on voit au travers.
// La couleur de chaque ombre (MultiMesh) règle sa présence : alpha 0, elle n'est plus là.
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform vec4 corps : source_color = vec4(0.015, 0.015, 0.03, 0.6);
uniform vec4 bord : source_color = vec4(0.62, 0.68, 0.85, 0.85);
uniform float finesse = 2.6;
uniform float fumee = 0.25;

void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), finesse);
	float bas = 1.0 - smoothstep(0.7, 1.0, UV.y);
	ALBEDO = mix(corps.rgb, bord.rgb, f);
	ALPHA = mix(corps.a, bord.a, f) * COLOR.a * mix(1.0, bas, fumee);
}
