// Pierres et mottes projetées : elles volent, touchent le terrain, roulent un peu, puis
// s'enfoncent. Leur hauteur d'arrivée est celle du relevé de la zone.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled, skip_vertex_transform;
#include "nuee.gdshaderinc"

uniform sampler2D matiere : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D releve : hint_default_black, filter_linear, repeat_disable;  // absent : le sol du nœud
uniform vec4 cadre = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec3 teinte : source_color = vec3(1.0);
uniform vec3 lueur : source_color = vec3(1.0, 0.36, 0.09);
uniform float chaud = 0.0;      // leurs fentes rougeoient, puis s'éteignent
uniform float tremble_m = 0.0;  // avant de partir, elles sautillent

varying vec3 repos;
varying float vie;
varying float tirage;

mat3 tourner(vec3 axe, float a) {
	float c = cos(a);
	float s = sin(a);
	vec3 n = axe * (1.0 - c);
	return mat3(n.x * axe + vec3(c, axe.z * s, -axe.y * s), n.y * axe + vec3(-axe.z * s, c, axe.x * s), n.z * axe + vec3(axe.y * s, -axe.x * s, c));
}

void vertex() {
	vec3 y = MODEL_MATRIX[1].xyz;
	vec3 z = MODEL_MATRIX[2].xyz;
	vec3 v = MODEL_MATRIX[0].xyz;
	vec3 o = MODEL_MATRIX[3].xyz;
	tirage = INSTANCE_CUSTOM.x;
	float t = vecu(y.x, y.y, tirage);
	vie = clamp(t / y.y, 0.0, 1.0);
	float grand = t < 0.0 ? 0.0 : y.z;
	float vol = max(2.0 * v.y / max(z.x, 0.1), 0.05);
	float s = min(t, vol + 0.35);
	vec3 ou = o + v * vec3(1.0, 0.0, 1.0) * (min(t, vol) + 0.35 * (1.0 - exp(-max(t - vol, 0.0) * 4.0)) * 0.5);
	float saut = t < vol ? v.y * t - 0.5 * z.x * t * t : max(0.0, 0.16 * v.y * (t - vol) - 0.5 * z.x * (t - vol) * (t - vol));
	float terrain = textureLod(releve, (ou.xz - cadre.xy) * cadre.zw, 0.0).r;
	saut += tremble_m * abs(sin(TIME * mix(17.0, 29.0, fract(tirage * 9.0)) + tirage * 50.0));
	float base = mix(o.y, terrain, clamp(t / vol, 0.0, 1.0) * step(0.001, dot(v, v)));
	ou.y = base + saut + grand * 0.25 - grand * 1.6 * smoothstep(0.8, 1.0, vie);
	mat3 r = tourner(normalize(vec3(tirage - 0.5, 0.3, fract(tirage * 7.0) - 0.5)), tirage * 40.0 + z.z * min(t, vol + 0.3));
	repos = VERTEX;
	VERTEX = (VIEW_MATRIX * vec4(ou + r * VERTEX * grand, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(r * NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 n = texture(bruit, repos.xy * 0.5 + repos.z * 0.4 + tirage);
	ALBEDO = texture(matiere, repos.xz * 0.35 + repos.y * 0.3 + tirage).rgb * teinte * (0.75 + 0.5 * n.r);
	ROUGHNESS = 1.0;
	float veine = pow(1.0 - abs(n.g * 2.0 - 1.0), 7.0);
	EMISSION = lueur * chaud * veine * exp(-vie * 5.0) * 2.5;
}
