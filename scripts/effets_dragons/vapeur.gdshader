// La vapeur du lac : des nappes basses et larges, sans contour, qui s'effilochent en montant.
// Rien d'une bouffée ronde : le bruit seul lui donne sa forme.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
#include "nuee.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(0.7, 0.75, 0.76);
uniform float opacite = 0.4;
uniform float jour = 1.0;    // comme la fumée (nuees.gd)
uniform float large = 2.4;   // sa largeur, pour une hauteur de 1
uniform vec3 vent = vec3(0.5, 0.0, 0.25);

varying float vie;
varying float tirage;
varying float voile;

void vertex() {
	vec3 y = MODEL_MATRIX[1].xyz;
	tirage = INSTANCE_CUSTOM.x;
	float t = vecu(y.x, y.y, tirage);
	vie = clamp(t / y.y, 0.0, 1.0);
	vec3 ou = voler(MODEL_MATRIX[3].xyz, MODEL_MATRIX[0].xyz, MODEL_MATRIX[2].xyz, max(t, 0.0), y.y);
	ou += vent * max(t, 0.0);
	float grand = t < 0.0 ? 0.0 : y.z * (0.6 + 0.4 * vie) * (1.0 + INSTANCE_CUSTOM.y * vie);
	vec3 vue = (VIEW_MATRIX * vec4(ou, 1.0)).xyz;
	voile = smoothstep(1.0, 4.0, -vue.z);
	VERTEX = vue + vec3(VERTEX.x * large, VERTEX.y + 0.4, 0.0) * grand;
}

void fragment() {
	vec2 c = UV - 0.5;
	float n = texture(bruit, UV * vec2(0.3 * large, 0.42) + tirage * 3.7 + vec2(0.06, 0.2) * vie).r;
	float m = texture(bruit, UV * vec2(0.55 * large, 0.8) - tirage * 5.1 + vec2(-0.12, 0.34) * vie).b;
	float plein = 1.0 - smoothstep(0.0, 0.5, length(c));
	float a = plein * smoothstep(0.3 + 0.35 * vie, 0.95, n * 0.6 + m * 0.4 + 0.45 * plein);
	a *= smoothstep(0.0, 0.2, vie) * (1.0 - smoothstep(0.4, 1.0, vie)) * smoothstep(1.0, 0.82, UV.y);
	ALBEDO = teinte * mix(0.75, 1.25, clamp(0.5 - c.y + (m - 0.45), 0.0, 1.0)) * jour;
	ALPHA = clamp(a * opacite * voile, 0.0, 1.0);
}
