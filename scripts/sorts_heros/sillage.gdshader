// Le flou d'une lame qui passe : des filets d'acier très fins, plus denses vers la pointe,
// qui s'éteignent aussitôt. Une lame lente n'en laisse pas.
//   UV.x : âge du passage (0 : maintenant, 1 : effacé) ; UV.y : de la garde (0) à la pointe (1)
//   COLOR.a : vitesse de la lame à cet endroit (0 à 1)
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;

uniform sampler2D nuages : filter_linear_mipmap, repeat_enable;
uniform vec3 acier : source_color = vec3(0.72, 0.75, 0.78);
uniform float force = 0.42;
uniform float hasard = 0.0;

void fragment() {
	float le_long = UV.y;
	float fils = texture(nuages, vec2(UV.x * 0.10 + hasard, le_long * 2.6 + hasard * 3.7)).r;
	fils = smoothstep(0.35, 0.85, fils);
	// Le tranchant se voit surtout au bout ; le bord extrême reste net.
	float large = smoothstep(0.15, 0.95, le_long) * smoothstep(1.0, 0.985, le_long);
	float bout = smoothstep(0.90, 0.985, le_long) * smoothstep(1.0, 0.99, le_long);
	float reste = pow(1.0 - clamp(UV.x, 0.0, 1.0), 1.7);
	ALBEDO = mix(acier * 0.75, acier * 1.25, max(fils, bout));
	ALPHA = clamp((large * mix(0.12, 0.85, fils) + bout * 0.6) * reste * COLOR.a * force, 0.0, 1.0);
}
