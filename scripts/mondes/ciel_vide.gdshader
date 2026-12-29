shader_type sky;
render_mode use_quarter_res_pass;
// Le ciel du vide : une nuit violette et sale, un halo froid d'où vient la lumière, et des
// nuées noires qui tournent lentement. Pas d'étoiles bien rangées : rien n'est chez nous.

uniform vec3 fond : source_color = vec3(0.02, 0.014, 0.036);
uniform vec3 nuee : source_color = vec3(0.19, 0.125, 0.31);
uniform vec3 halo : source_color = vec3(0.42, 0.42, 0.66);
uniform vec3 halo_vers = vec3(0.47, 0.57, -0.67);

float hasard(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float nuage(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hasard(i), hasard(i + vec3(1, 0, 0)), f.x), mix(hasard(i + vec3(0, 1, 0)), hasard(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hasard(i + vec3(0, 0, 1)), hasard(i + vec3(1, 0, 1)), f.x), mix(hasard(i + vec3(0, 1, 1)), hasard(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float volutes(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 5; k++) {
		v += a * nuage(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

void sky() {
	if (AT_QUARTER_RES_PASS) {
		vec3 d = EYEDIR;
		float tour = TIME * 0.006;
		d.xz = mat2(vec2(cos(tour), sin(tour)), vec2(-sin(tour), cos(tour))) * d.xz;
		vec3 q = d * 2.6;
		q += 0.9 * vec3(volutes(q + 3.0), volutes(q + 11.0), volutes(q + 7.0));
		COLOR = vec3(volutes(q), 0.0, 0.0);
		ALPHA = 1.0;
	} else {
		float v = smoothstep(0.42, 0.78, QUARTER_RES_COLOR.r);
		float vers = max(dot(EYEDIR, normalize(halo_vers)), 0.0);
		vec3 c = mix(fond, nuee, v);
		// Une lueur sale à l'horizon : les pierres et le boss s'y découpent.
		c += nuee * 0.55 * exp(-abs(EYEDIR.y) * 5.0) * (0.6 + 0.4 * v);
		c += halo * (0.5 * pow(vers, 14.0) + 0.12 * pow(vers, 3.0)) * (0.35 + 0.65 * v);
		c += halo * 1.6 * smoothstep(0.9988, 0.9993, vers) * (0.5 + 0.5 * v);
		COLOR = c;
	}
}
