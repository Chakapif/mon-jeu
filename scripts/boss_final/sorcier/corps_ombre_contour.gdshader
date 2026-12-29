shader_type spatial;
// Le bord de ton ombre : un liseré violet, net contre le corps, qui part en fumée vers le
// haut. Il a une épaisseur en mètres, et jamais moins de « points » à l'écran.
render_mode unshaded, cull_front, blend_mix, depth_draw_never, shadows_disabled;

uniform vec3 violet : source_color = vec3(0.7, 0.42, 1.0);
uniform float presence : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D trous : hint_default_white, filter_linear_mipmap;  // blanc : aucun
uniform float epaisseur_m = 0.035;
uniform float points = 1.6;     // pour une image de 720 lignes
uniform float recul_m = 0.1;    // il passe derrière elle : une silhouette, pas des traits

varying float volute;

float vague(vec3 p) {
	return 0.5 + 0.25 * sin(p.x * 9.0 + p.y * 5.0 - TIME * 3.1) + 0.25 * sin(p.z * 11.0 - p.y * 7.0 - TIME * 4.3);
}

void vertex() {
	vec3 monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	volute = vague(monde);
	vec4 ici = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 vers = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float un_point = 2.0 * -ici.z / (abs(PROJECTION_MATRIX[1][1]) * 720.0);
	ici.xyz += vers * max(epaisseur_m * (0.5 + 1.6 * volute * volute), un_point * points);
	ici.xyz += (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * epaisseur_m * volute;
	ici.xyz *= 1.0 + recul_m / length(ici.xyz);
	POSITION = PROJECTION_MATRIX * ici;
}

void fragment() {
	if (texture(trous, UV).a < 0.4) {
		discard;
	}
	ALBEDO = violet;
	ALPHA = mix(0.95, 0.35, volute * volute) * smoothstep(0.3, 0.9, presence);
}
