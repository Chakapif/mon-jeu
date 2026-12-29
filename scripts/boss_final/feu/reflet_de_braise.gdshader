shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Le reflet du Phénix sur la lave : une lueur floue, sans forme d'oiseau, qui réchauffe la
// croûte sous lui et bat comme un cœur. Seul le vrai en a une : elle doit se voir de loin. La
// lave est orange partout, donc son milieu est presque blanc, et rien d'autre ne bat ainsi.

uniform vec3 bord : source_color = vec3(0.88, 0.16, 0.03);
uniform vec3 couleur : source_color = vec3(1.0, 0.66, 0.23);
uniform float force = 0.9;
uniform float battements_s = 0.9;

varying vec3 ici;

float hasard(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float nuage(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x),
		mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	ici = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float air = nuage(ici.xz * 0.9 + vec2(TIME * 0.6, -TIME * 0.45)) * 0.7 + nuage(ici.xz * 2.7 - TIME * 0.8) * 0.3;
	// Le bord fond et ondule : on ne voit jamais où elle s'arrête.
	float bat = 0.5 + 0.5 * sin(TIME * battements_s * TAU);
	bat *= bat;
	float r = length(UV * 2.0 - 1.0) * mix(1.12, 0.92, bat) + (air - 0.5) * 0.35;
	float lueur = 1.0 - smoothstep(0.0, 1.0, r);
	lueur = pow(lueur, 1.5);
	ALBEDO = mix(mix(bord, couleur, smoothstep(0.02, 0.25, lueur)), vec3(1.0, 0.95, 0.82), smoothstep(0.2, 0.75, lueur));
	ALPHA = clamp(lueur * (0.75 + 0.5 * air) * force * mix(0.72, 1.15, bat), 0.0, 1.0);
}
