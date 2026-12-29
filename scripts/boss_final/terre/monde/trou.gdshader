// L'entonnoir d'un trou : le sable coule le long de ses parois, jusqu'au noir du fond.
// UV.x : le tour ; UV.y : la profondeur, de 0 au bord à 1 au fond.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 clair : source_color = vec3(0.6, 0.53, 0.43);
uniform vec3 sombre : source_color = vec3(0.36, 0.31, 0.25);
uniform float ouvert = 1.0;

void vertex() {
	float ronge = (textureLod(bruit, vec2(UV.x * 2.0, UV.y * 0.7), 0.0).r - 0.5) * 0.5;
	VERTEX.xz *= ouvert * (1.0 + ronge * smoothstep(0.02, 0.4, UV.y));
}

void fragment() {
	float coule = TIME * 0.42;
	float filets = texture(bruit, vec2(UV.x * 5.0, UV.y * 0.55 - coule)).b;
	float gros = texture(bruit, vec2(UV.x * 2.0 + 0.3, UV.y * 0.35 - coule * 0.45)).r;
	vec3 g = texture(grain, vec2(UV.x * 9.0, UV.y * 3.0 - coule * 2.2)).rgb;
	float nuit = pow(clamp(1.0 - UV.y, 0.0, 1.0), 2.6);
	ALBEDO = mix(sombre, clair, clamp(filets * 0.7 + gros * 0.6 - 0.2, 0.0, 1.0)) * (0.45 + 1.1 * g) * nuit * 0.9;
	ROUGHNESS = 1.0;
}
