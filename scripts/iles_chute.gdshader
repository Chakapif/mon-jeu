shader_type spatial;
// Des pierres se détachent des îles et tombent dans le vide (iles_decor.gd). Donnée de l'instance :
// r départ, g période (s), b hauteur de chute (m), a tournoiement.
render_mode diffuse_lambert, specular_disabled, shadows_disabled;
uniform vec3 teinte = vec3(0.12, 0.115, 0.105);
uniform float lueur = 0.0;
void vertex() {
	float t = mod(TIME + INSTANCE_CUSTOM.r * INSTANCE_CUSTOM.g, INSTANCE_CUSTOM.g);
	float chute = 4.9 * t * t;
	float a = t * INSTANCE_CUSTOM.a;
	mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	VERTEX.xy = r * VERTEX.xy; NORMAL.xy = r * NORMAL.xy;
	VERTEX.yz = r * VERTEX.yz; NORMAL.yz = r * NORMAL.yz;
	VERTEX *= step(chute, INSTANCE_CUSTOM.b) * smoothstep(0.0, 0.15, t);
	vec4 monde = MODEL_MATRIX * vec4(VERTEX, 1.0);
	monde.y -= chute;
	VERTEX = (VIEW_MATRIX * monde).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * NORMAL, 0.0)).xyz);
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}
void fragment() {
	ALBEDO = teinte;
	EMISSION = teinte * lueur;
	ROUGHNESS = 1.0;
}
