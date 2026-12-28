shader_type spatial;
// Fumée et poussière : une image toujours face à la caméra. Les images du dossier
// assets/effets/particules ont un fond noir : leur clarté sert de transparence, sinon
// chaque bouffée serait un carré.
render_mode unshaded, depth_draw_never, shadows_disabled;

uniform sampler2D image : filter_linear_mipmap, repeat_disable;

void vertex() {
	float angle = INSTANCE_CUSTOM.x;
	float taille = length(MODEL_MATRIX[0].xyz);
	mat4 face = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]),
			normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	VERTEX = vec3(VERTEX.x * cos(angle) - VERTEX.y * sin(angle),
			VERTEX.x * sin(angle) + VERTEX.y * cos(angle), 0.0) * taille;
	MODELVIEW_MATRIX = VIEW_MATRIX * face;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * texture(image, UV).r;
}
