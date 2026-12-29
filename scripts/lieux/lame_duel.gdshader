shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;
// La lame prend la couleur de ce qu'il faut faire : or pour parer, braise pour esquiver.
// Posé par-dessus l'épée (material_overlay). Rien quand « force » vaut 0.

uniform vec3 couleur : source_color = vec3(1.0, 0.85, 0.55);
uniform float force = 0.0;
// UV2.x : la place du point le long de la lame, de 0 (la garde) à 1 (la pointe).

void vertex() {
	VERTEX += NORMAL * 0.004;
}

void fragment() {
	float le_long = UV2.x;
	float bord = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.6);
	// Un éclat court de la garde à la pointe : c'est lui qu'on voit de loin.
	float eclat = pow(max(0.0, 1.0 - abs(fract(le_long * 0.5 - TIME * 0.9) - 0.5) * 3.0), 3.0);
	float lame = smoothstep(-0.05, 0.1, le_long);
	ALBEDO = couleur * force * lame * (0.35 + 1.4 * bord + 1.2 * eclat);
}
