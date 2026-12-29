shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Une bulle d'air que l'on croise : un carré tourné vers la caméra, où le jour ne prend
// que le bord et un reflet. Jamais une bille grise.

uniform vec3 couleur : source_color = vec3(0.8, 0.92, 0.95);
uniform float force = 0.75;

void vertex() {
	vec4 centre = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	centre.xy += VERTEX.xy;
	VERTEX = centre.xyz;
	POSITION = PROJECTION_MATRIX * centre;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float d = length(q);
	float bille = 1.0 - smoothstep(0.86, 1.0, d);
	float bord = smoothstep(0.55, 0.92, d) * (0.6 - 0.4 * q.y);
	float eclat = 1.0 - smoothstep(0.05, 0.24, length(q - vec2(-0.32, -0.42)));
	ALBEDO = mix(couleur, vec3(1.0), eclat);
	ALPHA = bille * clamp(0.08 + bord + eclat, 0.0, 1.0) * force * smoothstep(0.6, 2.5, -VERTEX.z);
}
