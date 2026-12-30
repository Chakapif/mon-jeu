// La pluie : des fils d'eau dans une boîte qui suit la caméra. Presque rien tout près des
// yeux, ni devant une annonce : elle ne cache jamais le combat.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 teinte : source_color = vec3(0.62, 0.68, 0.78);
uniform float opacite = 0.16;
uniform vec3 chute = vec3(3.5, -26.0, 1.5);  // mètres par seconde, vent compris
uniform vec3 boite = vec3(26.0, 18.0, 26.0);
uniform float eclat = 0.0;                   // un éclair au loin l'allume

varying float force;

void vertex() {
	vec3 hasard = INSTANCE_CUSTOM.xyz;
	vec3 coin = CAMERA_POSITION_WORLD - boite * 0.5;
	vec3 ou = coin + mod(hasard * boite + chute * TIME * (0.85 + 0.3 * INSTANCE_CUSTOM.w) - coin, boite);
	vec3 axe = normalize(chute);
	vec3 vers = normalize(CAMERA_POSITION_WORLD - ou);
	vec3 cote = normalize(cross(axe, vers) + vec3(0.0001));
	float loin = distance(ou, CAMERA_POSITION_WORLD);
	vec3 monde = ou + axe * (UV.y - 0.5) * mix(0.5, 1.1, INSTANCE_CUSTOM.w) + cote * (UV.x - 0.5) * (0.010 + 0.0011 * loin);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(monde, 1.0)).xyz;
	force = smoothstep(2.0, 5.0, loin) * smoothstep(13.0, 8.0, loin);
}

void fragment() {
	ALBEDO = teinte * (1.0 + eclat);
	ALPHA = opacite * force * smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.65, UV.y) * (1.0 - abs(UV.x * 2.0 - 1.0));
}
