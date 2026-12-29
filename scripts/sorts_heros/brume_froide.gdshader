// Aux pieds d'un ennemi ralenti : quelques petites volutes froides qui traînent au ras du
// sol et tournent lentement autour de lui. Un seul dessin, une seule lecture d'image.
// Toutes partent des pieds de l'ennemi, quel que soit le côté où il regarde. Échelle x : taille
// (m) ; INSTANCE_CUSTOM : écart (m), puis tirage ; COLOR : teinte.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D nuages : filter_linear_mipmap, repeat_enable;
uniform float fond_s = 0.7;
uniform float age = 0.0;       // en secondes, sur l'horloge du givre
uniform float fin_a = 1000.0;
uniform float tourne = 0.35;   // rad/s

varying float tirage;
varying float force;

void vertex() {
	tirage = INSTANCE_CUSTOM.w;
	float taille = length(MODEL_MATRIX[0].xyz);
	vec3 ecart = INSTANCE_CUSTOM.xyz;
	float a = tourne * TIME * mix(0.7, 1.3, tirage);
	vec3 ou = MODEL_MATRIX[3].xyz + vec3(ecart.x * cos(a) - ecart.z * sin(a), ecart.y, ecart.x * sin(a) + ecart.z * cos(a));
	float souffle = 0.5 + 0.5 * sin(TIME * mix(0.8, 1.5, tirage) + tirage * TAU);
	ou.y += 0.08 * souffle;
	force = mix(0.65, 1.0, souffle) * smoothstep(0.0, 0.4, age) * (1.0 - smoothstep(0.0, fond_s, age - fin_a));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ou, 1.0));
	// Plus large que haute : elle rampe.
	VERTEX = vec3(VERTEX.xy * vec2(1.35, 0.7) * taille, 0.0);
	// Un peu rapprochée, sans changer l'image : le sol ne la tranche pas.
	float loin = -(MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z;
	float rapproche = clamp((loin - taille * 0.4) / max(loin, 0.01), 0.3, 1.0);
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * rapproche, 1.0);
}

void fragment() {
	float n = texture(nuages, UV * 0.5 + vec2(tirage * 3.7, tirage * 1.9 - TIME * 0.05)).r;
	float rond = 1.0 - smoothstep(0.12, 0.5, length(UV - 0.5) + (n - 0.5) * 0.3);
	ALBEDO = COLOR.rgb * mix(0.8, 1.15, n);
	ALPHA = clamp(rond * mix(0.5, 1.1, n) * force * COLOR.a, 0.0, 1.0);
}
