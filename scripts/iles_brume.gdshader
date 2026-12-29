shader_type spatial;
// De la brume qui passe entre les îles (iles_decor.gd) : de grands voiles tournés vers la vue. Ils
// s'effacent près d'elle : jamais un mur blanc devant le joueur. Donnée de l'instance : r départ,
// g ampleur du passage (m), b force.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D filets : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte = vec3(0.4, 0.44, 0.5);
uniform float force = 0.3;
uniform float pres = 14.0;
uniform float loin = 170.0;
varying float part;
varying float depart;
void vertex() {
	vec4 centre = MODEL_MATRIX[3];
	float t = TIME * 0.05 + INSTANCE_CUSTOM.r * 6.283;
	centre.xz += vec2(sin(t), cos(t * 0.7)) * INSTANCE_CUSTOM.g;
	vec4 vue = VIEW_MATRIX * centre;
	float d = length(vue.xyz);
	part = smoothstep(pres, pres * 2.2, d) * (1.0 - smoothstep(loin * 0.6, loin, d)) * INSTANCE_CUSTOM.b;
	depart = INSTANCE_CUSTOM.r;
	vue.xy += VERTEX.xy * vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	POSITION = PROJECTION_MATRIX * vue;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float rond = 1.0 - smoothstep(0.15, 1.0, length(p));
	float n = texture(filets, UV * vec2(0.55, 0.4) + vec2(depart * 5.0 + TIME * 0.008, depart * 3.0)).b;
	ALBEDO = teinte;
	ALPHA = rond * smoothstep(0.22, 0.85, n * 0.75 + rond * 0.35) * force * part;
}
