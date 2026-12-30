shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Une clarté qui monte du sol, tournée vers la caméra autour de la verticale. Elle s'éteint
// d'elle-même sur ses bords et avant de toucher la terre : aucune arête ne se voit.

uniform vec3 teinte : source_color = vec3(0.45, 0.72, 0.95);
uniform float force = 0.0;

void vertex() {
	vec3 vers = normalize(vec3(CAMERA_POSITION_WORLD.x - NODE_POSITION_WORLD.x, 0.0, CAMERA_POSITION_WORLD.z - NODE_POSITION_WORLD.z) + vec3(0.0001, 0.0, 0.0));
	vec3 droite = normalize(cross(vec3(0.0, 1.0, 0.0), vers));
	vec3 ici = NODE_POSITION_WORLD + droite * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(ici, 1.0)).xyz;
}

void fragment() {
	float large = 1.0 - smoothstep(0.0, 1.0, abs(UV.x - 0.5) * 2.0);
	float haut = 1.0 - UV.y;
	float monte = smoothstep(0.0, 0.16, haut) * pow(1.0 - haut, 1.6);
	float bat = 0.92 + 0.08 * sin(TIME * 0.9 + UV.x * 5.0);
	ALBEDO = teinte;
	ALPHA = large * large * monte * force * bat;
}
