shader_type spatial;
// L'eau calme de la plaine inondée : sombre, presque un miroir. Elle reflète le ciel (la radiance de
// l'ambiance) et la lune (la lumière du monde). Pas de seconde caméra : le pont ne s'y reflète pas.
// Bleu des sommets : la profondeur, de 0 à 4 m (terrain_monde.gd).
render_mode blend_mix, depth_draw_always, cull_disabled, specular_schlick_ggx;
uniform sampler2D ondes : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 fond : source_color = vec3(0.012, 0.022, 0.040);
uniform float metres = 9.0;
uniform float remous = 0.16;
uniform float vitesse = 0.012;
uniform float bord = 0.62;   // opacité au ras du sol
uniform float large = 0.97;  // opacité là où l'eau est profonde
varying vec3 monde;
varying float profondeur;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	profondeur = COLOR.b * 4.0;
}

void fragment() {
	vec2 n = texture(ondes, monde.xz / metres + TIME * vitesse).rg * 2.0 - 1.0;
	n += texture(ondes, monde.zx / (metres * 2.7) - TIME * vitesse * 0.7).rg * 2.0 - 1.0;
	// Au loin, les ondes se fondent : sinon l'eau scintille.
	n *= remous * (1.0 - 0.7 * smoothstep(20.0, 90.0, length(VERTEX)));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(n.x, 1.0, n.y)), 0.0)).xyz);
	ALBEDO = fond;
	ALPHA = mix(bord, large, smoothstep(0.0, 1.0, profondeur));
	ROUGHNESS = 0.07;
	SPECULAR = 0.6;
	METALLIC = 0.0;
}
