// Les filets de lumière du soin : ils sortent du sol autour de lui, s'enroulent en montant
// et lui entrent dans la poitrine. Un ruban par instance ; VERTEX.x : 0 à la queue, 1 en tête.
// INSTANCE_CUSTOM : tirage, angle de départ, sens (1 ou -1), retard (s).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nuages : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(0.75, 0.95, 0.7);
uniform float age = 0.0;
uniform float voyage_s = 0.85;
uniform float rayon = 1.1;
uniform float haut = 1.25;    // la poitrine
uniform float tours = 0.8;
uniform float large = 0.055;
uniform float energie = 1.1;

varying float force;
varying vec2 lu;

vec3 chemin(float v, float tirage, float angle, float sens) {
	float loin = rayon * mix(0.75, 1.15, tirage) * pow(1.0 - v, 0.75) + 0.08;
	float a = angle + sens * tours * mix(0.7, 1.3, tirage) * TAU * v * (0.5 + 0.5 * v);
	return vec3(cos(a) * loin, haut * smoothstep(0.0, 1.0, v) * mix(0.9, 1.12, tirage) + 0.03, sin(a) * loin);
}

void vertex() {
	float t = age - INSTANCE_CUSTOM.w;
	float u = VERTEX.x;
	float v = clamp(t / voyage_s - (1.0 - u) * 0.5, 0.0, 1.0);
	vec3 ici = chemin(v, INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.z) + MODEL_MATRIX[3].xyz;
	vec3 apres = chemin(min(v + 0.02, 1.02), INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.z) + MODEL_MATRIX[3].xyz;
	vec3 cote = normalize(cross(apres - ici, CAMERA_POSITION_WORLD - ici) + vec3(1e-5));
	float ventre = large * smoothstep(0.0, 0.7, u) * (1.0 - smoothstep(0.92, 1.0, u)) * mix(0.6, 1.3, INSTANCE_CUSTOM.x);
	VERTEX = (VIEW_MATRIX * vec4(ici + cote * VERTEX.y * ventre * 2.0, 1.0)).xyz;
	MODELVIEW_MATRIX = mat4(1.0);
	force = u * u * step(0.0001, v) * (1.0 - smoothstep(0.93, 1.0, v));
	lu = vec2(v * 1.6 + INSTANCE_CUSTOM.x * 7.0, UV.y);
}

void fragment() {
	float n = texture(nuages, vec2(lu.x, lu.y * 0.12 + age * 0.15)).r;
	float coeur = 1.0 - abs(lu.y * 2.0 - 1.0);
	float voile = coeur * coeur * smoothstep(0.25, 0.65, n);
	ALBEDO = mix(teinte, vec3(1.0), 0.5 * coeur * coeur * coeur) * (voile + 0.7 * pow(coeur, 8.0)) * force * energie;
}
