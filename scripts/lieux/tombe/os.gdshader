shader_type spatial;
// De très vieux os, sans image : bruns dans les creux, usés sur les bosses, la neige dessus.
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 creux : source_color = vec3(0.30, 0.255, 0.20);
uniform vec3 usure : source_color = vec3(0.66, 0.61, 0.51);
uniform vec3 blanc : source_color = vec3(0.80, 0.83, 0.87);
uniform float neige : hint_range(0.0, 1.0) = 0.5;
varying vec3 ici;
varying vec3 haut;
varying vec3 sens;
void vertex() { ici = VERTEX; sens = NORMAL; haut = normalize(MODEL_NORMAL_MATRIX * NORMAL); }
float grain(vec3 p, vec3 n, float pas) {
	vec3 a = pow(abs(n), vec3(4.0)); a /= a.x + a.y + a.z;
	return texture(bruit, p.zy * pas).r * a.x + texture(bruit, p.xz * pas).r * a.y + texture(bruit, p.xy * pas).r * a.z;
}
void fragment() {
	vec3 n = normalize(sens);
	float taches = grain(ici, n, 0.11);
	float fibres = grain(ici * vec3(1.0, 0.25, 1.0), n, 0.9);
	vec3 c = mix(creux, usure, smoothstep(0.32, 0.68, taches * 0.6 + fibres * 0.4));
	float part = smoothstep(0.45, 0.8, normalize(haut).y + (taches - 0.5) * 0.9 + (neige - 0.5));
	ALBEDO = mix(c, blanc, part);
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(vec3(fibres - 0.5, taches - 0.5, fibres - taches) * 0.7, 0.0)).xyz * (1.0 - part) / max(length(MODEL_MATRIX[0].xyz), 0.001));
}
