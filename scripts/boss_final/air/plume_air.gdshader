// Une plume du nid, portée par le vent : du duvet gris au pied, des barbes serrées et penchées,
// avec des manques, et l'or qui gagne vers la pointe. Éclairée comme le reste du nid.
// UV.x : de part et d'autre de la hampe, de -1 à 1 ; UV.y : du pied à la pointe.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 doree : source_color = vec3(0.62, 0.46, 0.2);
uniform vec3 brune : source_color = vec3(0.17, 0.12, 0.08);
uniform vec3 duvet : source_color = vec3(0.42, 0.39, 0.35);
varying float graine;

void vertex() {
	graine = fract(sin(float(INSTANCE_ID) * 12.99) * 437.6);
}

void fragment() {
	float bord = abs(UV.x);
	float barbe = UV.y * 34.0 - bord * 6.0;
	float n = texture(bruit, vec2(floor(barbe) * 0.13 + graine, 0.4 + sign(UV.x) * 0.2)).r;
	// Une vane plus étroite que l'autre, un pied nu, une pointe fine.
	float forme = pow(sin(PI * pow(clamp(UV.y * 0.9 + 0.08, 0.0, 1.0), 0.8)), 0.6) * mix(0.72, 1.0, n) * (UV.x > 0.0 ? 1.0 : 0.72);
	float large = UV.y < 0.12 ? 0.07 : max(forme, 0.05);
	float loin = fwidth(barbe);  // de loin, les barbes se fondent au lieu de scintiller
	if (bord > large || (bord > 0.12 && bord > large * 0.6 && fract(barbe) < 0.25 && loin < 0.6)) {
		discard;
	}
	float hampe = 1.0 - smoothstep(0.03, 0.08, bord);
	float raies = 0.5 + 0.5 * sin(UV.y * 21.0 + graine * 6.0 + bord * 2.0);
	vec3 teinte = mix(brune, doree, smoothstep(0.25, 0.75, UV.y * 0.75 + 0.35 * raies * (1.0 - UV.y) + 0.25 * (n - 0.5)));
	teinte = mix(duvet, teinte, smoothstep(0.12, 0.32, UV.y + 0.15 * (n - 0.5)));
	teinte *= mix(1.0, 0.7 + 0.45 * fract(barbe), 1.0 - smoothstep(0.3, 0.8, loin));
	ALBEDO = mix(teinte, vec3(0.55, 0.47, 0.34), hampe);
	ROUGHNESS = 0.95;
	BACKLIGHT = teinte * 0.35;
}
