shader_type spatial;
// Un trait de foudre : un ruban toujours face à la caméra, blanc au milieu, teinté autour.
// NORMAL : le sens du trait ; UV.x : le bord (0 ou 1) ; UV2.x : la demi-largeur en mètres.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 teinte : source_color = vec3(0.62, 0.74, 1.0);
uniform float force = 1.0;

void vertex() {
	vec3 ici = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 sens = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 bord = normalize(cross(sens, normalize(ici)));
	// De loin, il garde au moins deux pixels de cœur.
	float large = max(UV2.x, -ici.z * 0.006);
	POSITION = PROJECTION_MATRIX * vec4(ici + bord * (UV.x * 2.0 - 1.0) * large, 1.0);
}

void fragment() {
	float loin = abs(UV.x * 2.0 - 1.0);
	float coeur = smoothstep(0.16, 0.04, loin);
	float halo = pow(1.0 - loin, 3.0);
	ALBEDO = (vec3(1.0) * coeur * 1.6 + teinte * halo * 0.9) * force * COLOR.a;
}
