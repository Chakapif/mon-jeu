shader_type spatial;
// Là où la foudre est tombée : le sol noirci en étoile, avec des veines qui luisent encore
// une seconde. « temps » va de 0 à 1 : la trace s'efface à la fin.
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;

uniform vec3 teinte : source_color = vec3(0.62, 0.74, 1.0);
uniform float graine = 0.0;
uniform float temps = 0.0;

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 k = vec2(127.1, 311.7);
	float a = fract(sin(dot(i, k)) * 43758.5);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), k)) * 43758.5);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), k)) * 43758.5);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), k)) * 43758.5);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float loin = length(p);
	float tour = atan(p.y, p.x);
	float branches = grain(vec2(tour * 3.2 + graine, loin * 1.5 + graine)) * 0.65 + grain(vec2(tour * 9.0, loin * 4.0) + graine) * 0.35;
	float noir = smoothstep(0.75, 0.05, loin / (0.45 + branches * 0.75)) * (0.6 + 0.4 * grain(p * 14.0 + graine));
	float veine = smoothstep(0.07, 0.0, abs(grain(p * 5.0 + graine) - 0.5)) * smoothstep(0.7, 0.1, loin);
	float chaud = exp(-temps * 9.0);
	ALBEDO = vec3(0.012, 0.011, 0.012) + (teinte + 0.2) * veine * chaud * 1.6;
	ALPHA = clamp(max(noir * 0.85, veine * chaud), 0.0, 1.0) * smoothstep(1.0, 0.7, temps);
}
