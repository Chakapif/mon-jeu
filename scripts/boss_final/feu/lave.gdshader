shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// La lave du Phénix : des plaques de croûte noire qui dérivent, et la roche fondue
// dans les fentes. La hauteur de la croûte est dans l'alpha de son image : le creux
// brûle, la bosse est froide. Une lente marbrure ouvre et referme la croûte, donc le
// motif ne se répète pas à l'œil. Opaque et à plat : les annonces relisent le sol.

uniform sampler2D croute : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D croute_relief : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform float taille_m = 9.0;
uniform float derive_m_s = 0.12;
uniform float eclat = 1.25;
// 0 : la croûte couvre tout ; 1 : presque plus de croûte.
uniform float ouverture : hint_range(0.0, 1.0) = 0.36;
// Le combat fini, le lac se fige.
uniform float froid : hint_range(0.0, 1.0) = 0.0;
uniform vec3 teinte_croute : source_color = vec3(0.56, 0.52, 0.52);

varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Du rouge sombre au jaune pâle, comme un métal qui chauffe.
vec3 braise(float t) {
	return vec3(1.2 * smoothstep(0.0, 0.8, t), 0.50 * t * t * t + 0.13 * t * t, 0.13 * t * t * t * t);
}

void fragment() {
	vec2 p = monde.xz;
	float t = TIME * (1.0 - froid);
	float ici = texture(bruit, p * 0.009 + vec2(t * 0.0021, 0.0)).r;
	float la = texture(bruit, p * 0.013 - vec2(0.0, t * 0.0027) + 0.37).r;
	// Les plaques se poussent. Un calcul lisse, pas le bruit : étiré, il se verrait en carrés.
	vec2 glisse = vec2(sin(p.y * 0.23 + t * 0.10) + 0.5 * sin(p.x * 0.41 + p.y * 0.17 - t * 0.07),
		sin(p.x * 0.19 - t * 0.09) + 0.5 * sin(p.y * 0.37 - p.x * 0.13 + t * 0.06));
	vec2 uv = (p + glisse * 0.9 + vec2(t, t * 0.6) * derive_m_s) / taille_m;
	vec4 c = texture(croute, uv);
	// La même croûte, trois fois plus grande et tournée : de grandes plaques.
	vec2 large = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv * 0.31;
	float plaque = texture(croute, large).a;
	float hauteur = c.a * 0.62 + plaque * 0.38;

	float zone = clamp((ici * 0.6 + la * 0.4 - 0.5) * 2.4 + 0.5, 0.0, 1.0);
	float seuil = mix(0.30, 0.74, zone * ouverture * 2.0 * (1.0 - froid)) - froid * 0.22;
	float chaud = 1.0 - smoothstep(seuil - 0.24, seuil + 0.05, hauteur);
	// Une peau plus sombre se forme sur la roche fondue et se plisse.
	float peau = texture(bruit, uv * vec2(3.3, 1.7) + glisse * 0.05).r;
	float coeur = chaud * mix(0.62, 1.0, smoothstep(0.38, 0.66, peau));
	float bat = 0.94 + 0.06 * sin(TIME * 1.3 + ici * 20.0);

	ALBEDO = c.rgb * teinte_croute * (1.0 - chaud);
	EMISSION = braise(coeur * bat) * eclat * (1.0 - froid * 0.55)
		// La lueur des fentes remonte sur le bord des plaques.
		+ vec3(0.30, 0.035, 0.004) * (1.0 - smoothstep(seuil, seuil + 0.26, hauteur)) * (1.0 - froid * 0.7);
	// À plat : la droite de l'image est l'est, son haut le nord.
	vec2 b = (texture(croute_relief, uv).xy * 2.0 - 1.0) * 1.3 * (1.0 - chaud);
	NORMAL = normalize((VIEW_MATRIX * vec4(b.x, 1.0, -b.y, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
