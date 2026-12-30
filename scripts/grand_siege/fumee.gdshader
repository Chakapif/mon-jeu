shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// Une colonne de fumée : étroite en bas, large en haut, couchée par le vent. Une seule image,
// debout, qui se tourne vers l'œil.

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte = vec3(0.10, 0.12, 0.155);
uniform float force = 0.62;
uniform float decale = 0.0;

void vertex() {
	vec3 ici = MODEL_MATRIX[3].xyz;
	vec3 vers = INV_VIEW_MATRIX[3].xyz - ici;
	vec3 large = normalize(vec3(vers.z, 0.0, -vers.x));
	vec3 p = ici + large * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	float haut = 1.0 - UV.y;
	p += vec3(0.32, 0.0, 0.22) * VERTEX.y * haut;  // le vent
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
}

void fragment() {
	float haut = 1.0 - UV.y;
	float t = TIME * 0.035 + decale;
	float large = mix(0.10, 0.44, sqrt(haut));
	float plis = texture(bruit, vec2(UV.x * 0.55 + decale, UV.y * 0.8 + t)).r;
	float fins = texture(bruit, vec2(UV.x * 1.5 - decale, UV.y * 2.1 + t * 2.3)).r;
	float x = abs(UV.x - 0.5 + (plis - 0.5) * 0.30 * haut) / large;
	float corps = (1.0 - smoothstep(0.35, 1.0, x)) * smoothstep(0.30, 0.68, plis * 0.6 + fins * 0.4 + 0.16 * (1.0 - haut));
	ALPHA = corps * smoothstep(0.0, 0.05, haut) * (1.0 - smoothstep(0.45, 1.0, haut)) * force;
	ALBEDO = teinte * mix(0.65, 1.35, fins);
}
