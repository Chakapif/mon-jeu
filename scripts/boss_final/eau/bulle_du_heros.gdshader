// La grande bulle d'air autour du héros : l'eau la déforme, le jour n'en prend que le dessus
// et le bord, plus vif par endroits : c'est lui qui montre où est le héros. Au milieu, presque rien.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(0.72, 0.92, 0.95);
varying vec3 sens;    // du centre vers la peau, dans le monde

void vertex() {
	vec3 n = normalize(VERTEX);
	// Quelques centimètres : elle tremble, sa taille ne change pas.
	VERTEX *= 1.0 + 0.018 * sin(n.y * 5.0 + TIME * 3.1) + 0.014 * sin(n.x * 7.0 - TIME * 2.3 + n.z * 4.0);
	sens = mat3(MODEL_MATRIX) * n;
}

void fragment() {
	vec3 n = normalize(sens);
	float face = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float eau = 0.6 * texture(bruit, n.xz * 0.45 + vec2(TIME * 0.05, n.y * 0.4)).r + 0.4 * texture(bruit, n.zy * 0.9 - TIME * 0.07).r;
	float bord = pow(1.0 - face, 2.3) * mix(0.6, 1.0, smoothstep(0.3, 0.7, eau + 0.18 * n.y));
	float jour = smoothstep(0.35, 0.95, n.y);
	// Le ciel de l'eau, renvoyé par le dessus de la peau, déchiré par les vagues.
	float reflet = jour * smoothstep(0.52, 0.72, eau) * (0.25 + 0.75 * (1.0 - face));
	ALBEDO = mix(couleur, vec3(1.0), clamp(reflet, 0.0, 1.0));
	ALPHA = clamp(0.025 + bord * (1.05 + 0.25 * jour) + reflet * 0.4, 0.0, 0.92);
}
