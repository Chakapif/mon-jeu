shader_type spatial;
// Une coulée d'eau qui tombe : un filet étiré vers le bas, brillant d'un côté, sans contour.
// Pour des particules qui tombent droit (mise_en_scene.gd, quand Cethiel sort du lac).
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

varying float graine;

void vertex() {
	graine = fract(float(INSTANCE_ID) * 0.618);
	// Toujours face à la vue, mais debout : l'eau tombe.
	vec3 droite = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	float grand = length(MODEL_MATRIX[1].xyz) * mix(0.55, 1.35, graine);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(droite * grand, 0.0), vec4(0.0, grand, 0.0, 0.0),
			vec4(cross(droite, vec3(0.0, 1.0, 0.0)), 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// Fin en haut, gonflé au tiers bas, rompu en deux ou trois perles.
	float large = mix(0.10, 0.62, smoothstep(-1.0, 0.45, p.y)) * sqrt(max(0.0, 1.0 - pow(max(p.y - 0.2, 0.0) / 0.8, 2.0)));
	float perles = 0.65 + 0.35 * sin(p.y * 9.0 + graine * 20.0);
	float eau = smoothstep(1.0, 0.25, abs(p.x) / max(large * perles, 0.001)) * smoothstep(-1.0, -0.4, p.y);
	float eclat = smoothstep(0.35, 0.0, abs(p.x / max(large, 0.001) + 0.35)) * smoothstep(-0.2, 0.4, p.y);
	ALBEDO = mix(vec3(0.36, 0.45, 0.50), vec3(0.86, 0.92, 0.95), eclat);
	ALPHA = eau * mix(0.34, 0.8, eclat);
}
