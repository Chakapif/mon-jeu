shader_type spatial;
// Les toiles du tremplin (tremplin_decor.gd) : le souffle les dresse ; il s'arrête, elles pendent.
// UV2 : hauteur de l'attache, part de la longueur. r des points : ton ; b : départ du mouvement.
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 teinte = vec3(1.0);
uniform float lueur = 0.0;
uniform float souffle = 1.0;
void vertex() {
	float part = UV2.y, t = TIME * mix(1.2, 6.5, souffle) + COLOR.b * 6.283;
	float dresse = VERTEX.y - UV2.x;
	VERTEX.y = UV2.x + dresse * mix(-1.0, 1.0, souffle);
	vec2 dehors = normalize(VERTEX.xz + 0.001);
	float onde = sin(t - part * 7.0) + 0.5 * sin(t * 1.7 - part * 12.0);
	VERTEX.xz += (dehors * 0.10 + vec2(-dehors.y, dehors.x) * 0.17) * onde * part * mix(0.25, 1.0, souffle);
	VERTEX.xz -= dehors * dresse * 0.25 * (1.0 - souffle);
}
void fragment() {
	// une toile passée au soleil : la trame de l'image, sans ses grandes taches
	float trame = dot(texture(image, UV).rgb, vec3(0.3, 0.59, 0.11)) / 0.038;
	vec3 toile = vec3(mix(1.0, trame, 0.22));
	ALBEDO = toile * teinte * COLOR.r;
	EMISSION = ALBEDO * lueur;
	BACKLIGHT = ALBEDO * 0.8;
	ROUGHNESS = 1.0;
}
