shader_type sky;
// Un ciel d'orage, sans TIME : il n'est calculé qu'une fois. La lune est derrière l'armée.
uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec3 haut : source_color = vec3(0.10, 0.13, 0.18);
uniform vec3 bas : source_color = vec3(0.22, 0.27, 0.33);
uniform vec3 lueur : source_color = vec3(0.58, 0.65, 0.73);
uniform vec3 lune_ou = vec3(-0.32, 0.46, -0.83);

void sky() {
	float y = max(EYEDIR.y, 0.0);
	vec2 p = EYEDIR.xz / (y + 0.18);
	float n = texture(bruit, p * 0.045).r * 0.6 + texture(bruit, p * 0.13 + 0.37).r * 0.4;
	vec3 c = mix(bas, haut, smoothstep(0.0, 0.55, y)) * mix(0.55, 1.45, n);
	float lune = max(dot(normalize(EYEDIR), normalize(lune_ou)), 0.0);
	c += lueur * (pow(lune, 14.0) * 0.30 + pow(lune, 90.0) * 0.9) * smoothstep(0.30, 0.75, n);
	COLOR = c;
}
