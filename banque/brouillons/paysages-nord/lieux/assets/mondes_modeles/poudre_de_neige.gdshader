shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Un grain de neige emporté par le vent : un trait fin, toujours couché dans le sens de sa course,
// qui pâlit à ses deux bouts et s'efface tout près de l'œil.
varying float vie;
varying float pres;

void vertex() {
	vie = sin(clamp(INSTANCE_CUSTOM.y, 0.0, 1.0) * PI);
	vec3 place = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
	vec3 vent = normalize(mat3(VIEW_MATRIX) * vec3(0.93, -0.1, 0.35));
	vec3 cote = normalize(cross(vent, normalize(place) + vec3(0.0001)));
	float taille = length(MODEL_MATRIX[0].xyz);
	pres = smoothstep(0.8, 3.0, -place.z);
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = place + (vent * VERTEX.x + cote * VERTEX.y) * taille;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	ALBEDO = vec3(0.78, 0.84, 0.92);
	ALPHA = 0.7 * vie * pres * smoothstep(0.0, 0.3, UV.x) * smoothstep(1.0, 0.7, UV.x);
}
