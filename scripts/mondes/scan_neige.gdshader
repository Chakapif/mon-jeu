shader_type spatial;
// Un rocher scanné garde sa couleur ; la neige tient sur ses replats, lus dans son relief.
uniform sampler2D couleur : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap;
uniform sampler2D neige : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(0.50, 0.54, 0.61);
uniform vec3 neige_teinte : source_color = vec3(0.74, 0.82, 0.94);
uniform float dessus = 0.70;   // 1 : seulement à plat ; 0 : aussi sur les murs ; 2 : pas de neige
uniform float douceur = 0.10;
varying vec3 p;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 t = texture(relief, UV).xyz * 2.0 - 1.0;
	t.z = sqrt(max(0.0, 1.0 - dot(t.xy, t.xy)));
	vec3 n = normalize(TANGENT * t.x + BINORMAL * t.y + NORMAL * t.z);
	float haut = (INV_VIEW_MATRIX * vec4(n, 0.0)).y;
	float g = texture(bruit, p.xz / 9.0 + p.y * 0.04).r - 0.5;
	float c = smoothstep(dessus - douceur, dessus + douceur, haut + g * 0.45);
	ALBEDO = mix(texture(couleur, UV).rgb * teinte, texture(neige, p.xz / 3.5).rgb * neige_teinte, c);
	NORMAL = normalize(mix(n, NORMAL, c * 0.5));
	ROUGHNESS = mix(0.92, 0.8, c);
	SPECULAR = 0.35;
}
