// Des racines que le feu mange : elles noircissent, une ligne de braise court dessus, et ce
// qu'elle a passé tombe en cendre. « part » : de 0 (intactes) à 1 (il n'en reste rien).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D ecorce : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(0.47, 0.34, 0.22);
uniform vec3 braise : source_color = vec3(1.0, 0.36, 0.06);
uniform float part = 0.0;
varying vec3 ici;

void vertex() {
	ici = VERTEX;
}

void fragment() {
	float n = 0.65 * texture(bruit, ici.xz * 0.30 + ici.y * 0.21).r + 0.35 * texture(bruit, ici.zy * 0.9 + ici.x * 0.5).r;
	n = smoothstep(0.28, 0.72, n);  // étalé de 0 à 1 : le feu avance d'un bout à l'autre
	float reste = n - mix(-0.12, 1.02, part);  // sous zéro : déjà en cendre
	if (reste < 0.0) {
		discard;
	}
	float noirci = 1.0 - smoothstep(0.04, 0.45, reste);
	float feu = 1.0 - smoothstep(0.0, 0.12, reste);
	float fentes = smoothstep(0.62, 0.8, texture(bruit, ici.xy * 1.3 + ici.z).b) * noirci;
	ALBEDO = mix(texture(ecorce, UV).rgb * teinte * COLOR.rgb, vec3(0.018, 0.015, 0.013), noirci);
	ROUGHNESS = 1.0;
	EMISSION = braise * (feu * 2.6 + fentes * 0.9 * (0.6 + 0.4 * sin(TIME * 17.0 + n * 40.0)));
}
