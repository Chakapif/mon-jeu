// Ce qu'une éruption jette : des blocs de croûte noire, encore en feu dans leurs fentes.
// INSTANCE_CUSTOM : angle, deux tirages, retard. La pose de l'instance dit d'où il part.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 chaud : source_color = vec3(1.0, 0.36, 0.05);
uniform float age = 0.0;
uniform float vie_s = 1.3;
uniform float gros_m = 0.5;
uniform float haut_m = 5.0;   // le plus haut qu'ils montent

varying vec3 grain;
varying float froid;

void vertex() {
	vec4 h = INSTANCE_CUSTOM;
	float t = max(age - h.w * 0.12, 0.0);
	float g = 24.0;
	float saut = sqrt(2.0 * g * haut_m * mix(0.25, 1.0, h.y));
	vec2 sens = vec2(cos(h.x * TAU), sin(h.x * TAU));
	vec3 vol = vec3(sens.x, 0.0, sens.y) * t * mix(0.8, 5.0, h.z);
	vol.y = saut * t - 0.5 * g * t * t - 0.4;
	float tour = t * mix(3.0, 11.0, h.z) + h.y * 9.0;
	mat3 roule = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(tour), sin(tour)), vec3(0.0, -sin(tour), cos(tour)));
	float taille = gros_m * mix(0.25, 1.0, h.y * h.y) * step(0.0001, t) * (1.0 - smoothstep(0.85, 1.0, age / vie_s));
	grain = VERTEX * 0.4 + h.xyz;
	VERTEX = roule * VERTEX * taille + vol;
	NORMAL = roule * NORMAL;
	froid = clamp(t / vie_s, 0.0, 1.0);
}

void fragment() {
	float n = texture(bruit, grain.xy + grain.z).r;
	float fente = 1.0 - smoothstep(0.03, 0.10, abs(n - 0.5));
	ALBEDO = vec3(0.045, 0.036, 0.034) * (0.5 + n);
	ROUGHNESS = 0.9;
	EMISSION = chaud * (fente * 1.2 + 0.18) * (1.0 - froid * 0.8);
}
