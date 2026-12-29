shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, specular_schlick_ggx;

uniform vec4 eau_claire : source_color = vec4(0.20, 0.56, 0.58, 0.62);
uniform vec4 eau_profonde : source_color = vec4(0.07, 0.32, 0.45, 0.78);
uniform float amplitude_vague = 0.04;
uniform float vitesse_vague = 0.55;
// Part du ciel que l'eau reflète. 1 : tout, comme n'importe quelle matière ; 0 : rien, elle garde sa couleur.
uniform float part_du_ciel = 1.0;

varying vec3 position_monde;

void vertex() {
	float t = TIME * vitesse_vague;
	vec3 monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase1 = monde.x * 0.42 + t;
	float phase2 = monde.z * 0.52 - t * 0.8;
	float phase3 = (monde.x + monde.z) * 0.28 + t * 0.55;
	float h = (sin(phase1) + 0.7 * sin(phase2) + 0.5 * sin(phase3)) * amplitude_vague;
	VERTEX.y += h;
	float dhdx = (0.42 * cos(phase1) + 0.5 * 0.28 * cos(phase3)) * amplitude_vague;
	float dhdz = (0.7 * 0.52 * cos(phase2) + 0.5 * 0.28 * cos(phase3)) * amplitude_vague;
	NORMAL = normalize(vec3(-dhdx, 1.0, -dhdz));
	position_monde = monde + vec3(0.0, h, 0.0);
}

void fragment() {
	float t = TIME * vitesse_vague;
	float n = sin(position_monde.x * 0.13 + t * 0.6) * 0.5 + sin(position_monde.z * 0.17 - t * 0.45) * 0.5;
	n = clamp(n * 0.5 + 0.5, 0.0, 1.0);
	ALBEDO = mix(eau_claire.rgb, eau_profonde.rgb, n);
	ALPHA = mix(eau_claire.a, eau_profonde.a, n);
	ROUGHNESS = 0.14;
	SPECULAR = 0.55;
	METALLIC = 0.0;
	RADIANCE = vec4(vec3(0.0), 1.0 - part_du_ciel);
}
