shader_type spatial;
// L'air qui file le long du planeur : un voile de brume étiré, sans bord. La particule est
// orientée vers l'arrière (son axe Z) ; le voile tourne autour pour faire face à la vue.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;

varying float graine;

void vertex() {
	graine = fract(float(INSTANCE_ID) * 0.618);
	vec3 long = normalize(MODEL_MATRIX[2].xyz);
	vec3 vue = normalize(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	vec3 large = normalize(cross(long, vue) + vec3(0.0, 0.0001, 0.0));
	vec3 ou = MODEL_MATRIX[3].xyz + long * VERTEX.y * mix(0.7, 1.6, graine) + large * VERTEX.x;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(ou, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float brume = texture(bruit, vec2(UV.x * 0.25 + graine, UV.y * 0.8 + graine * 3.0)).r;
	float fil = exp(-p.x * p.x * 7.0) * (1.0 - smoothstep(0.35, 1.0, abs(p.y)));
	ALBEDO = vec3(0.80, 0.84, 0.88);
	ALPHA = fil * smoothstep(0.30, 0.72, brume) * 0.34;
}
