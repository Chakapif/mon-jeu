// Braises, étincelles et brins d'herbe : un petit trait étiré dans le sens de sa course.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "nuee.gdshaderinc"

uniform vec3 teinte : source_color = vec3(1.0, 0.36, 0.09);
uniform vec3 coeur : source_color = vec3(1.0, 0.8, 0.42);
uniform float energie = 2.0;
uniform float couvre = 0.0;  // 1 : un brin mat, qui n'éclaire pas

varying float vie;
varying float tirage;

void vertex() {
	vec3 y = MODEL_MATRIX[1].xyz;
	tirage = INSTANCE_CUSTOM.x;
	float t = vecu(y.x, y.y, tirage);
	vie = clamp(t / y.y, 0.0, 1.0);
	vec3 z = MODEL_MATRIX[2].xyz;
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 v = MODEL_MATRIX[0].xyz;
	vec3 valse = vec3(sin(t * 5.0 + tirage * 40.0), sin(t * 3.7 + tirage * 90.0), cos(t * 4.3 + tirage * 70.0)) * 0.12 * z.z * vie;
	vec3 ou = (VIEW_MATRIX * vec4(voler(o, v, z, max(t, 0.0), y.y) + valse, 1.0)).xyz;
	vec3 puis = (VIEW_MATRIX * vec4(voler(o, v, z, max(t, 0.0) + 0.03, y.y) + valse, 1.0)).xyz;
	vec2 sens = puis.xy - ou.xy;
	float file = length(sens);
	sens = file > 0.0005 ? sens / file : vec2(0.0, 1.0);
	float grand = t < 0.0 ? 0.0 : y.z * (1.0 - vie * vie);
	float long = grand + min(file * INSTANCE_CUSTOM.w, grand * 8.0);
	ou.xy += sens * VERTEX.y * long + vec2(sens.y, -sens.x) * VERTEX.x * grand;
	VERTEX = ou * 0.99;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float a = clamp(1.3 - dot(p, p) * 1.3, 0.0, 1.0);
	float bat = 0.7 + 0.3 * sin(TIME * 19.0 + tirage * 80.0);
	vec3 feu = mix(coeur, teinte, smoothstep(0.0, 0.5, vie)) * mix(energie * bat * (1.0 - 0.7 * vie), 1.0, couvre);
	ALBEDO = feu * a;
	ALPHA = a * mix(0.4, 1.0, couvre);
}
