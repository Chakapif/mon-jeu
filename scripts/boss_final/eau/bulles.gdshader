shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// Les bulles d'un courant : des grappes de petites billes d'air, tournées vers la caméra.
// Chaque grappe glisse jusqu'à la place de la suivante, puis recommence.

uniform vec4 couleur : source_color = vec4(0.85, 1.0, 1.0, 0.5);
uniform float vitesse = 9.0;
uniform float pas = 5.0;
uniform float presence = 1.0;
uniform float force = 1.0;

varying float graine;

void vertex() {
	// INSTANCE_CUSTOM : taille, hasard, place dans la section (x, y).
	float taille = INSTANCE_CUSTOM.x * mix(0.7, 1.0, force) * step(INSTANCE_CUSTOM.y, mix(0.3, 1.0, force));
	vec3 place = vec3(-INSTANCE_CUSTOM.zw * (1.0 - mix(0.3, 1.0, force)), fract(TIME * vitesse / pas) * pas);
	graine = INSTANCE_CUSTOM.y;
	vec4 centre = MODELVIEW_MATRIX * vec4(place, 1.0);
	centre.xy += VERTEX.xy * taille * smoothstep(1.2, 4.0, -centre.z);
	VERTEX = centre.xyz;
	POSITION = PROJECTION_MATRIX * centre;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float vue = 0.0;
	float eclat = 0.0;
	for (int i = 0; i < 5; i++) {
		float h = fract(sin(float(i) * 78.233 + graine * 311.7) * 43758.5453);
		float k = fract(h * 57.31);
		vec2 c = vec2(cos(h * 6.28), sin(h * 6.28)) * k * 0.68;
		float r = mix(0.09, 0.27, fract(h * 91.7)) * (i == 0 ? 1.35 : 1.0);
		vec2 q = (p - c) / r;
		float d = length(q);
		float bille = 1.0 - smoothstep(0.92, 1.0, d);
		// Le jour prend le haut de la bille, et son reflet dort en bas.
		vue = max(vue, bille * (0.10 + 0.75 * smoothstep(0.62, 0.97, d) * (0.55 - 0.45 * q.y)));
		eclat = max(eclat, bille * (1.0 - smoothstep(0.05, 0.22, length(q - vec2(-0.32, -0.42)))));
	}
	ALBEDO = mix(mix(couleur.rgb, vec3(0.8, 0.92, 0.95), 0.6), vec3(1.0), eclat);
	ALPHA = clamp(vue + eclat, 0.0, 1.0) * clamp(couleur.a * 1.4, 0.0, 1.0) * presence;
}
