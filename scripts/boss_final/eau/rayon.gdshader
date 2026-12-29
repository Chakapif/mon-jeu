shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Un rai de jour dans l'eau : un long cône, plus fort en haut, qui tremble.
uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec3 couleur : source_color = vec3(0.35, 0.6, 0.65);
uniform float force = 0.2;
uniform float presence : hint_range(0.0, 1.0) = 1.0;
varying vec3 vue;
varying float hasard;
void vertex() {
	vue = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	hasard = fract(MODEL_MATRIX[3].x * 0.137 + MODEL_MATRIX[3].z * 0.071);
}
void fragment() {
	// De face il est plein, par la tranche il s'efface : on ne voit jamais le cône.
	float face = pow(abs(dot(normalize(NORMAL), normalize(vue))), 1.6);
	float y = UV.y * 2.0;  // le tour d'un CylinderMesh ne va que de 0 à 0,5
	float n = texture(bruit, vec2(UV.x * 1.5 + hasard + TIME * 0.012, TIME * 0.021 + hasard * 3.0)).r;
	ALBEDO = couleur * force;
	ALPHA = presence * face * smoothstep(0.42, 0.72, n) * smoothstep(1.0, 0.25, y) * smoothstep(0.0, 0.1, y)
		* smoothstep(4.0, 22.0, length(vue)) * exp(-length(vue) * 0.007);
}
