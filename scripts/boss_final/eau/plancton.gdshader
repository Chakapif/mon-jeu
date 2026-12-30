shader_type spatial;
// Un grain de plancton qui s'allume : un point vif et sa lueur, tournés vers la caméra.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float maintenant = 0.0;
varying float force;

void vertex() {
	// INSTANCE_CUSTOM : naissance, durée, taille.
	float age = (maintenant - INSTANCE_CUSTOM.x) / max(INSTANCE_CUSTOM.y, 0.01);
	force = (age < 0.0 || age > 1.0) ? 0.0 : 1.0 - age * age;
	// Chacun palpite à son rythme.
	force *= 0.75 + 0.25 * sin(maintenant * 5.0 + INSTANCE_CUSTOM.z * 60.0);
	vec4 centre = MODELVIEW_MATRIX * vec4(sin(maintenant * 1.3 + INSTANCE_CUSTOM.x * 40.0 + vec3(0.0, 2.1, 4.2)) * 0.12, 1.0);
	centre.xy += VERTEX.xy * INSTANCE_CUSTOM.z * step(0.001, force);
	VERTEX = centre.xyz;
	POSITION = PROJECTION_MATRIX * centre;
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float point = exp(-r * r * 60.0);
	float lueur = exp(-r * r * 7.0) * (1.0 - smoothstep(0.7, 1.0, r));
	ALBEDO = mix(vec3(0.12, 0.5, 1.0), vec3(0.8, 0.95, 1.0), point);
	ALPHA = clamp(point + lueur * 0.42, 0.0, 1.0) * force;
}
