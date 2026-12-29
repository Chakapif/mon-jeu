shader_type spatial;
// Les bannières du pied de l'escalier (iles_decor.gd). r des points : ce que le vent fait bouger ; b : départ.
render_mode diffuse_lambert_wrap, specular_disabled, cull_disabled;
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 teinte = vec3(1.0);
uniform float lueur = 0.0;
varying float pli;
void vertex() {
	float t = TIME * 1.7 + COLOR.b * 6.283;
	float bas = COLOR.r;
	pli = sin(t - UV.y * 6.5 + UV.x * 2.4) + 0.5 * sin(t * 1.9 - UV.y * 11.0 - UV.x * 3.0);
	VERTEX.z += (pli * 0.16 + 0.10) * bas;
	VERTEX.x += (sin(t * 0.7) * 0.10 + 0.10) * bas * bas;
	VERTEX.y += bas * bas * 0.08 * sin(t * 0.9);
}
void fragment() {
	vec4 c = texture(image, UV);
	if (c.a < 0.5) { discard; }
	ALBEDO = c.rgb * teinte * (0.85 + 0.18 * pli * COLOR.r);
	EMISSION = ALBEDO * lueur;
	BACKLIGHT = c.rgb * 0.35;
	ROUGHNESS = 1.0;
}
