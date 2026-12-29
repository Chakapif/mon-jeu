shader_type spatial;
// Bois, corde, fer et toile des ponts et du tremplin (iles_decor.gd) : une seule image, ouvrages.webp.
// Couleur des points : r ombre et ton ; v souplesse au vent ; b départ du mouvement.
render_mode diffuse_lambert, specular_disabled, cull_disabled;
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte = vec3(1.0);
uniform float lueur = 0.0;
uniform float vent = 0.0;
void vertex() {
	float t = TIME * 3.1 + COLOR.b * 6.283 - COLOR.g * 5.0;
	VERTEX += vec3(sin(t), sin(t * 1.7) * 0.4, cos(t * 0.83)) * COLOR.g * vent;
}
void fragment() {
	ALBEDO = texture(image, UV).rgb * teinte * COLOR.r;
	EMISSION = ALBEDO * lueur;
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = 1.0;
}
