// Une moitié de rocher : ce qui dépasse de la cassure n'est pas dessiné. Par la
// fente on voit l'envers des faces, peint comme une cassure bien plate.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D dessin : source_color, filter_linear_mipmap;
uniform vec3 cassure : source_color = vec3(0.47, 0.50, 0.53);
uniform vec3 travers = vec3(1.0, 0.0, 0.0); // perpendiculaire à la cassure, dans le modèle
uniform float cote = 1.0; // 1 ou -1 : la moitié gardée

varying vec3 point;

void vertex() {
	point = VERTEX;
}

void fragment() {
	float ecart = dot(point, travers) + 0.10 * sin(point.y * 5.0) + 0.05 * sin(point.y * 13.0);
	if (ecart * cote < 0.0) {
		discard;
	}
	ROUGHNESS = 1.0;
	if (FRONT_FACING) {
		ALBEDO = texture(dessin, UV).rgb;
	} else {
		ALBEDO = cassure;
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(-cote * travers, 0.0)).xyz);
	}
}
