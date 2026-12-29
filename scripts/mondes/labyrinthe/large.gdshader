shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx, shadows_disabled;
// La mer au large du labyrinthe : les couleurs et les reflets de scripts/eau.gdshader, sans
// transparence. Les deux se touchent à 160 m du centre : changer l'une, c'est changer l'autre.

uniform vec4 eau_claire : source_color = vec4(0.20, 0.56, 0.58, 1.0);
uniform vec4 eau_profonde : source_color = vec4(0.07, 0.32, 0.45, 1.0);
uniform float vitesse_vague = 0.55;

varying vec3 position_monde;

void vertex() {
	position_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * vitesse_vague;
	float n = sin(position_monde.x * 0.13 + t * 0.6) * 0.5 + sin(position_monde.z * 0.17 - t * 0.45) * 0.5;
	ALBEDO = mix(eau_claire.rgb, eau_profonde.rgb, clamp(n * 0.5 + 0.5, 0.0, 1.0));
	ROUGHNESS = 0.14;
	SPECULAR = 0.55;
}
