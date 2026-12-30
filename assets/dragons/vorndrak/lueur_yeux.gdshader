shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
// Le halo d'un œil : très faible, il ne se lit que sur l'ombre. Tourné vers la caméra, il s'éteint quand
// l'œil regarde ailleurs (la normale du carré est le regard).

uniform vec3 braise : source_color = vec3(0.55, 0.01, 0.004);
uniform float force = 0.5;
varying float vers;

void vertex() {
	vec3 centre = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 regard = normalize(MODEL_MATRIX[2].xyz);
	vers = smoothstep(0.0, 0.6, dot(regard, normalize(CAMERA_POSITION_WORLD - centre)));
	float taille = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * taille, INV_VIEW_MATRIX[1] * taille, INV_VIEW_MATRIX[2] * taille, vec4(centre, 1.0));
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float doux = pow(max(1.0 - r, 0.0), 2.6);
	ALBEDO = braise * force * doux * vers;
}
