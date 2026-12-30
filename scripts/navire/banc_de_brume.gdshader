shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Une nappe de brume debout sur la mer : pleine en bas, effilochée en haut, qui dérive.

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec3 couleur : source_color;
uniform float force = 1.0;
uniform float epaisseur = 0.0;
uniform vec2 taille = vec2(400.0, 30.0);

void fragment() {
	vec2 p = UV * taille / 70.0;
	float n = texture(bruit, p + TIME * vec2(0.004, 0.0015)).r * 0.6
			+ texture(bruit, p * 2.7 - TIME * vec2(0.007, -0.001)).r * 0.4;
	float bas = 1.0 - UV.y;  // 0 au ras de l'eau, 1 en haut
	float monte = epaisseur * 1.25;
	float corps = smoothstep(monte, monte * 0.25, bas + (n - 0.5) * 0.7);
	float bouts = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	ALBEDO = couleur * (0.9 + 0.25 * n);
	ALPHA = clamp(force * epaisseur * corps * bouts * smoothstep(1.0, 0.8, bas), 0.0, 1.0);
}
