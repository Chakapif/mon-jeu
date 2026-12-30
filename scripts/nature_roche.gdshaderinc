// La pierre des rochers de nature.gd : l'image du modèle, sa mousse, et un grain fin posé sur
// trois faces. Pour nature_roche.gdshader (entier) et nature_roche_fendue.gdshader (miné).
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
varying vec3 monde;
varying vec3 nm;

vec3 couleur_du_dehors(vec2 uv) {
	vec3 c = texture(image, uv).rgb;
	float g = dot(c, vec3(0.3, 0.59, 0.11));
	float vert = smoothstep(0.02, 0.10, (c.g - max(c.r, c.b) * 0.96) / max(g, 0.02) + 0.02);
	vec3 pierre = mix(vec3(g), c, saturation) * teinte;
	// grain fin : le modèle seul est flou de près
	vec3 f = pow(abs(nm), vec3(4.0)); f /= f.x + f.y + f.z;
	vec3 d = texture(detail, monde.xz * ech_detail).rgb * f.y + texture(detail, monde.xy * ech_detail).rgb * f.z + texture(detail, monde.zy * ech_detail).rgb * f.x;
	float gd = dot(d, vec3(0.3, 0.59, 0.11)) / moyenne;
	pierre *= clamp(gd, 0.45, 1.6);
	return mix(pierre, c * teinte_mousse * clamp(gd, 0.6, 1.6), vert * mousse);
}
