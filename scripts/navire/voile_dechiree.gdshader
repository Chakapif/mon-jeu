shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
// Une voile morte : la toile du modèle, noircie, délavée par le sel, et trouée. Les trous
// suivent la voile (son repère), pas le monde : ils avancent avec le navire.

uniform sampler2D toile : source_color, filter_linear_mipmap;
uniform vec3 crasse : source_color = vec3(0.10, 0.10, 0.095);
uniform float trous = 0.43;
varying vec3 ici;

float hasard(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float grain(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hasard(i), hasard(i + vec3(1, 0, 0)), f.x), mix(hasard(i + vec3(0, 1, 0)), hasard(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hasard(i + vec3(0, 0, 1)), hasard(i + vec3(1, 0, 1)), f.x), mix(hasard(i + vec3(0, 1, 1)), hasard(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	ici = VERTEX;
	VERTEX += NORMAL * sin(TIME * 0.9 + VERTEX.x * 0.8 + VERTEX.y * 0.5) * 0.05;
}

void fragment() {
	vec3 p = ici * vec3(0.8, 0.32, 0.8);
	float n = grain(p) * 0.5 + grain(p * 2.1) * 0.25 + grain(p * 4.3) * 0.15 + grain(p * 9.0) * 0.1;
	ALPHA = smoothstep(trous - 0.01, trous + 0.01, n);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = texture(toile, UV).rgb * crasse * mix(1.0, 2.2, smoothstep(0.5, 0.75, n));
	ROUGHNESS = 1.0;
}
