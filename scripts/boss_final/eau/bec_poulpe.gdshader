shader_type spatial;
render_mode cull_disabled;
// Le bec du vieux poulpe : une corne presque noire. Sous l'eau, rien ne l'éclaire de côté : le
// jour d'en haut et le bord plus clair dessinent sa forme, sinon ce ne serait qu'une tache.

uniform vec3 corne : source_color = vec3(0.13, 0.10, 0.09);
uniform vec3 arete : source_color = vec3(0.62, 0.60, 0.52);

varying vec3 ici;

void vertex() {
	ici = VERTEX;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(FRONT_FACING ? NORMAL : -NORMAL, 0.0)).xyz);
	float jour = clamp(n.y * 0.5 + 0.5, 0.0, 1.0);
	float bord = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.2);
	// Des stries de croissance, à peine marquées.
	float strie = 0.88 + 0.12 * sin(ici.z * 9.0 + sin(ici.x * 4.0 + ici.y * 3.0) * 1.6);
	ALBEDO = mix(corne * (0.35 + 1.5 * jour * jour), arete, clamp(bord * 0.55 + 0.35 * jour * jour * jour, 0.0, 1.0)) * strie;
	ROUGHNESS = 0.45;
	SPECULAR = 0.5;
}
