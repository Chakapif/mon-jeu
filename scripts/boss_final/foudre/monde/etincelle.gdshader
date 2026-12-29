// Des étincelles qui tombent des pointes de fer. Une instance par étincelle : MODEL_MATRIX dit
// d'où elle part, INSTANCE_CUSTOM fait son tirage. Tout se calcule ici, sans rien demander au jeu.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec3 coeur : source_color = vec3(0.88, 0.91, 1.0);
uniform vec3 halo : source_color = vec3(0.42, 0.46, 0.95);

varying float force;

void vertex() {
	float cycle = TIME * mix(0.22, 0.40, INSTANCE_CUSTOM.y) + INSTANCE_CUSTOM.x;
	float age = fract(cycle) * 2.6;
	force = smoothstep(0.0, 0.04, age) * (1.0 - smoothstep(0.35, 1.1, age));
	if (force <= 0.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		float a = fract(INSTANCE_CUSTOM.z * 17.0 + floor(cycle) * 0.37) * TAU;
		vec3 elan = vec3(cos(a) * 1.5, 1.0 + 2.2 * INSTANCE_CUSTOM.w, sin(a) * 1.5);
		vec3 ici = MODEL_MATRIX[3].xyz + elan * age + vec3(0.0, -4.9, 0.0) * age * age;
		vec3 file = elan + vec3(0.0, -9.8, 0.0) * age;
		vec3 oeil = CAMERA_POSITION_WORLD - ici;
		vec3 cote = normalize(cross(file, oeil) + vec3(0.00001));
		float large = max(0.014, length(oeil) * 0.0011);
		VERTEX = (VIEW_MATRIX * vec4(ici + file * 0.028 * (UV.x - 0.5) + cote * (UV.y - 0.5) * 2.0 * large, 1.0)).xyz;
	}
}

void fragment() {
	float r = length((UV - 0.5) * 2.0);
	ALBEDO = mix(halo, coeur, 1.0 - r) * pow(max(1.0 - r, 0.0), 1.3) * force * 1.6;
}
