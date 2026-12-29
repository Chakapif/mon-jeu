// La nappe d'acide au fond du ventre : épaisse, elle remue lentement, luit par en dessous et
// crève en bulles. Le bord mousse contre la paroi.
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(0.31, 0.78, 0.12);
uniform float rayon = 19.0;

varying vec2 ici;

float houle(vec2 p) {
	return texture(bruit, p * 0.035 + TIME * vec2(0.012, 0.007)).r + 0.5 * texture(bruit, p * 0.09 - TIME * vec2(0.011, 0.016)).r;
}

void vertex() {
	ici = VERTEX.xz;
	VERTEX.y += (houle(ici) - 0.75) * 0.5;
}

void fragment() {
	float loin = length(ici);
	if (loin > rayon) {
		discard;
	}
	float h = houle(ici);
	vec2 pente = vec2(houle(ici + vec2(0.12, 0.0)) - h, houle(ici + vec2(0.0, 0.12)) - h) * 3.2;
	// Des bulles qui gonflent en dôme et crèvent, chacune à son heure.
	vec2 q = ici * 0.9;
	vec2 n = fract(sin(vec2(dot(floor(q), vec2(127.1, 311.7)), dot(floor(q), vec2(269.5, 183.3)))) * 43758.5453);
	float age = fract(TIME * (0.12 + 0.2 * n.x) + n.y);
	vec2 du_centre = (fract(q) - 0.3 - 0.4 * n) / (0.03 + 0.17 * sqrt(age));
	float r = length(du_centre);
	float la = step(0.55, fract(n.x * 31.0)) * (1.0 - smoothstep(0.9, 0.95, age));
	float dome = la * (1.0 - smoothstep(0.86, 1.0, r));
	pente = mix(pente, -du_centre * 1.1, dome * smoothstep(0.1, 0.5, r));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-pente.x, 1.0, -pente.y)), 0.0)).xyz);
	// Une bile trouble : des nappes grasses, plus claires là où elle remonte du fond.
	float gras = texture(bruit, ici * 0.055 + vec2(TIME * 0.006, 0.3)).r;
	float veine = smoothstep(0.55, 1.05, h * 0.7 + 0.35 * texture(bruit, ici * 0.21 + TIME * 0.02).r);
	float ecume = texture(bruit, ici * 0.55 + gras * 0.6).r * texture(bruit, ici * 1.7).r;
	float mousse = smoothstep(rayon - 2.2, rayon - 0.2, loin + gras * 2.4 - 1.2);
	mousse = clamp(mousse * smoothstep(0.12, 0.42, ecume) + 0.35 * smoothstep(0.38, 0.6, ecume * (0.6 + gras)), 0.0, 1.0);
	vec3 bile = mix(teinte, vec3(dot(teinte, vec3(0.5, 0.45, 0.05))) * vec3(1.0, 0.86, 0.2), 0.62);
	ALBEDO = mix(bile * (0.10 + 0.22 * veine + 0.10 * gras), vec3(0.34, 0.33, 0.18), mousse * 0.8);
	ROUGHNESS = mix(0.10 + 0.12 * gras, 0.75, mousse);
	SPECULAR = 0.6;
	// Elle luit par en dessous : assez pour la voir monter dans le noir.
	EMISSION = bile * (0.10 + 0.75 * veine * veine + 0.16 * gras + 0.22 * dome * smoothstep(0.4, 1.0, r)) + vec3(0.06, 0.06, 0.025) * mousse;
}
