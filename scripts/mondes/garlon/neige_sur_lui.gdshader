shader_type spatial;
render_mode blend_mix, depth_draw_never, diffuse_lambert_wrap, specular_disabled;
// Posé par-dessus son corps (material_overlay) : la neige qui l'ensevelit, épaisse sur ce qui
// regarde le ciel, puis qui glisse par plaques. « couvert » : 1, il en est plein ; 0, rien.
uniform sampler2D bruit : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 blanc : source_color = vec3(0.76, 0.81, 0.89);
uniform float couvert = 0.0;
varying vec3 ici;

void vertex() {
	ici = VERTEX;
	VERTEX += NORMAL * 0.012 * couvert;
}

void fragment() {
	float haut = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float n = texture(bruit, ici.xz * 0.9 + ici.y * 0.5).r * 0.65 + texture(bruit, ici.zy * 2.7).r * 0.35;
	ALBEDO = blanc * mix(0.72, 1.05, n);
	ROUGHNESS = 1.0;
	// Même enseveli, le dessous et les creux de l'armure restent nus : un homme, pas une statue blanche.
	ALPHA = smoothstep(1.0 - couvert * 0.86, 1.14 - couvert * 0.86, haut * 0.55 + n * 0.62);
}
