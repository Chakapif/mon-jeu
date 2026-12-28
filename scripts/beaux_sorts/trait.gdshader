// Étincelle : un trait lumineux étiré dans le sens de sa course (particules
// alignées sur leur vitesse), tourné vers la caméra. Aucune texture.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec3 couleur : source_color = vec3(1.0, 0.5, 0.1);
uniform vec3 coeur : source_color = vec3(1.0, 0.95, 0.8);
uniform float energie = 2.0;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 axe = MODEL_MATRIX[1].xyz;
	vec3 cote = cross(normalize(axe + vec3(1e-5)), normalize(CAMERA_POSITION_WORLD - centre));
	cote = normalize(cote + vec3(1e-5)) * length(MODEL_MATRIX[0].xyz);
	VERTEX = (VIEW_MATRIX * vec4(centre + cote * VERTEX.x + axe * VERTEX.y, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 d = abs(UV * 2.0 - 1.0);
	float trait = (1.0 - d.x) * (1.0 - d.y * d.y);
	ALBEDO = mix(couleur, coeur, smoothstep(0.45, 0.9, trait)) * trait * energie * COLOR.a;
	ALPHA = 0.0;
}
