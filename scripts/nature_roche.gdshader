shader_type spatial;
// Rochers de nature.gd : l'image du modèle, sa mousse, et un grain fin posé sur trois faces.
// Fendu par le mineur (« cote » à 1 ou -1), ce qui dépasse de la cassure n'est pas dessiné.
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte = vec3(1.0);
uniform vec3 teinte_mousse = vec3(1.0);
uniform float mousse = 1.0;
uniform float saturation = 0.3;
uniform float ech_detail = 0.7;
uniform float moyenne = 0.15;
uniform float lueur = 0.0; // part de la couleur gardée à l'ombre
uniform float cote = 0.0;
uniform vec3 travers = vec3(1.0, 0.0, 0.0); // perpendiculaire à la cassure, dans le modèle
uniform vec3 cassure = vec3(0.16, 0.17, 0.18);
varying vec3 monde;
varying vec3 nm;
varying vec3 point;
void vertex() {
	point = VERTEX;
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	if (cote != 0.0 && (dot(point, travers) + 0.10 * sin(point.y * 5.0) + 0.05 * sin(point.y * 13.0)) * cote < 0.0) { discard; }
	vec3 c = texture(image, UV).rgb;
	float g = dot(c, vec3(0.3, 0.59, 0.11));
	float vert = smoothstep(0.02, 0.10, (c.g - max(c.r, c.b) * 0.96) / max(g, 0.02) + 0.02);
	vec3 pierre = mix(vec3(g), c, saturation) * teinte;
	// grain fin : le modèle seul est flou de près
	vec3 f = pow(abs(nm), vec3(4.0)); f /= f.x + f.y + f.z;
	vec3 d = texture(detail, monde.xz * ech_detail).rgb * f.y + texture(detail, monde.xy * ech_detail).rgb * f.z + texture(detail, monde.zy * ech_detail).rgb * f.x;
	float gd = dot(d, vec3(0.3, 0.59, 0.11)) / moyenne;
	pierre *= clamp(gd, 0.45, 1.6);
	vec3 col = mix(pierre, c * teinte_mousse * clamp(gd, 0.6, 1.6), vert * mousse);
	ALBEDO = col;
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 1.1;
	ROUGHNESS = 1.0;
	if (cote != 0.0 && !FRONT_FACING) {  // par la fente, l'intérieur : une cassure bien plate
		ALBEDO = cassure * clamp(gd, 0.6, 1.4);
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(-cote * travers, 0.0)).xyz);
	}
	EMISSION = ALBEDO * lueur;
}
