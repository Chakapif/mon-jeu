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
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-pente.x, 1.0, -pente.y)), 0.0)).xyz);
	// Des bulles qui gonflent et crèvent, chacune à son heure.
	vec2 q = ici * 0.9;
	vec2 n = fract(sin(vec2(dot(floor(q), vec2(127.1, 311.7)), dot(floor(q), vec2(269.5, 183.3)))) * 43758.5453);
	float age = fract(TIME * (0.25 + 0.3 * n.x) + n.y);
	float r = length(fract(q) - 0.3 - 0.4 * n) / (0.05 + 0.2 * age);
	float bulle = step(0.45, fract(n.x * 31.0)) * smoothstep(1.0, 0.85, r) * smoothstep(0.5, 0.95, r) * (1.0 - smoothstep(0.85, 1.0, age));
	float veine = smoothstep(0.62, 0.95, h * 0.75 + 0.2 * texture(bruit, ici * 0.21 + TIME * 0.02).r);
	float mousse = smoothstep(rayon - 1.6, rayon - 0.2, loin + texture(bruit, ici * 0.3).r * 1.2 - 0.6);
	ALBEDO = teinte * 0.12 + vec3(0.35, 0.4, 0.2) * mousse * 0.5;
	ROUGHNESS = 0.12 + 0.4 * mousse;
	SPECULAR = 0.7;
	EMISSION = teinte * (0.16 + 0.75 * veine + 0.9 * bulle + 0.25 * mousse);
}
