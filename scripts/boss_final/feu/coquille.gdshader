// La coquille d'un œuf du Phénix : une croûte de charbon bosselée, fendue, et la braise de cette
// vie au fond des fentes. Chaque coup l'ouvre un peu plus (« force »).
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(1.0, 0.66, 0.23);
uniform float rayon = 1.2;
uniform float force = 1.0;
varying vec3 place;
varying vec3 cote;

// Le même bruit vu de trois côtés : ni couture ni pôle.
vec4 autour(vec3 p, vec3 n, float serre) {
	vec3 w = pow(abs(n), vec3(3.0));
	w /= w.x + w.y + w.z;
	return texture(bruit, p.zy * serre) * w.x + texture(bruit, p.xz * serre + 0.37) * w.y + texture(bruit, p.xy * serre + 0.71) * w.z;
}

void vertex() {
	place = VERTEX / rayon;
	cote = NORMAL;
	vec3 w = abs(NORMAL);
	float bosse = textureLod(bruit, place.zy * 0.22, 3.0).r * w.x + textureLod(bruit, place.xz * 0.22 + 0.37, 3.0).r * w.y
		+ textureLod(bruit, place.xy * 0.22 + 0.71, 3.0).r * w.z;
	VERTEX += NORMAL * (bosse / (w.x + w.y + w.z) - 0.5) * 0.28 * rayon;
}

void fragment() {
	vec3 n = normalize(cote);
	vec4 large = autour(place, n, 0.27);
	vec4 serre = autour(place + (large.r - 0.5) * 0.3, n, 0.62);
	float grain = autour(place, n, 1.9).r;
	float ouvre = clamp((force - 1.0) * 0.35, 0.0, 1.0);
	float fente = pow(clamp(large.b * 1.08, 0.0, 1.0), mix(8.0, 6.0, ouvre)) + 0.7 * pow(clamp(serre.b * 1.05, 0.0, 1.0), mix(9.0, 6.5, ouvre));
	fente = clamp(fente * (0.8 + 0.5 * grain), 0.0, 1.0);
	float bat = 0.8 + 0.2 * sin(TIME * 2.4 + large.r * 9.0);
	float croute = 1.0 - smoothstep(0.08, 0.35, fente);
	ALBEDO = vec3(0.13, 0.108, 0.095) * (0.35 + 1.3 * grain) * croute;
	ROUGHNESS = mix(0.4, 0.95, croute);
	SPECULAR = 0.35;
	// Sombre au bord de la fente, puis la couleur de cette vie, presque blanche au fond.
	vec3 braise = couleur * vec3(0.55, 0.22, 0.16);
	EMISSION = mix(mix(braise, couleur, smoothstep(0.2, 0.7, fente)), vec3(1.0, 0.95, 0.85), smoothstep(0.75, 1.0, fente) * 0.45)
		* smoothstep(0.03, 0.3, fente) * bat * (0.75 + 0.35 * force);
	// La lave l'éclaire par-dessous et sur les bords : sa forme se détache de la roche noire.
	EMISSION += vec3(0.55, 0.16, 0.04) * croute * (0.16 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0) + 0.10 * smoothstep(0.2, -1.0, n.y)) * (0.4 + 1.2 * grain);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(large.r - 0.5, grain - 0.5, serre.r - 0.5, 0.0)).xyz * 1.3 * croute);
}
