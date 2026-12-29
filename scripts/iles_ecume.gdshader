shader_type spatial;
// Là où la cascade touche le lac : de l'eau battue, à la surface tant que l'île est hors de l'eau.
render_mode cull_disabled, depth_draw_never, diffuse_lambert_wrap, specular_disabled, shadows_disabled;
uniform sampler2D filets : filter_linear_mipmap, repeat_enable;
uniform float niveau = -0.6;
uniform vec3 blanche = vec3(0.55, 0.6, 0.62);
uniform float lueur = 0.0;
varying float sortie;
void vertex() {
	sortie = MODEL_MATRIX[3].y + UV2.x - niveau;
	VERTEX.y += niveau + 0.15 - (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}
void fragment() {
	if (sortie < 0.0) { discard; }
	vec2 p = UV - 0.5;
	float r = length(p) * 2.0, angle = atan(p.y, p.x) / 6.283;
	// L'écume part du pied de la chute vers le large, et se défait.
	float a = texture(filets, vec2(angle * 3.0 + 0.1 * sin(r * 5.0), r * 0.7 - TIME * 0.16)).b;
	float b = texture(filets, UV * 1.6 + vec2(TIME * 0.05, -TIME * 0.03)).b;
	float force = 1.0 - smoothstep(0.05, 1.0, r);
	ALBEDO = blanche;
	EMISSION = ALBEDO * lueur;
	ALPHA = smoothstep(0.98 - force, 1.25 - force * 0.8, a * 0.6 + b * 0.55) * smoothstep(1.0, 0.7, r) * 0.85;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
