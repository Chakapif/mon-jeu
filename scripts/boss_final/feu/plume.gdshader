// Une plume du Phénix plantée dans la lave : du charbon, et le feu qui la gagne par le
// bord. UV.x : de part et d'autre de la hampe, de -1 à 1 ; UV.y : du pied à la pointe.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 chaud : source_color = vec3(1.0, 0.36, 0.05);
uniform vec3 vif : source_color = vec3(1.0, 0.85, 0.45);
uniform float part = 0.0;

void vertex() {
	VERTEX.x += 0.05 * sin(TIME * 34.0 + VERTEX.y * 3.0) * part * UV.y;
}

void fragment() {
	float bord = abs(UV.x);
	// Des barbes, serrées et penchées, avec des manques.
	float barbe = UV.y * 26.0 - bord * 5.0;
	float n = texture(bruit, vec2(floor(barbe) * 0.13, 0.4 + sign(UV.x) * 0.2)).r;
	float forme = sin(PI * pow(clamp(UV.y, 0.0, 1.0), 0.75)) * mix(0.75, 1.05, n);
	float large = max(forme, 0.06);
	if (bord > large || (bord > 0.12 && bord > large * 0.55 && fract(barbe) < 0.22)) {
		discard;
	}
	float hampe = 1.0 - smoothstep(0.04, 0.09, bord);
	float gagne = smoothstep(0.75 - 0.75 * part, 1.0 - 0.45 * part, bord / large + 0.35 * (n - 0.5));
	ALBEDO = vec3(0.05, 0.035, 0.03) * (0.6 + n);
	ROUGHNESS = 0.8;
	EMISSION = mix(chaud, vif, gagne * part) * (gagne * (0.5 + 0.7 * part) + hampe * (0.25 + 0.75 * part));
}
