shader_type spatial;
// Une pièce bâtie (pierre levée, coque, chaîne) : sa matière scannée est posée en
// volume, sans dépliage, et la neige tient sur ce qui regarde le ciel.
// Point rouge : autre matière (non utilisée ici). Point vert : creux sombre.
uniform sampler2D corps : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D corps_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D neige : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(1.0);
uniform vec3 neige_teinte : source_color = vec3(0.74, 0.82, 0.94);
uniform float metres = 2.5;
uniform float rugueux = 0.88;
uniform float metal = 0.0;
uniform float dessus = 0.62;
uniform float relief = 1.0;
varying vec3 q;
varying vec3 no;
varying vec3 p;
varying vec3 nm;

void vertex() {
	q = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	no = NORMAL;
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(no);
	vec3 t = pow(abs(n), vec3(6.0));
	t /= t.x + t.y + t.z;
	vec3 c = texture(corps, q.zy / metres).rgb * t.x + texture(corps, q.xz / metres).rgb * t.y + texture(corps, q.xy / metres).rgb * t.z;
	vec3 a = texture(corps_relief, q.zy / metres).rgb * 2.0 - 1.0;
	vec3 b = texture(corps_relief, q.xz / metres).rgb * 2.0 - 1.0;
	vec3 d = texture(corps_relief, q.xy / metres).rgb * 2.0 - 1.0;
	vec3 r = vec3(0.0, a.y, a.x) * t.x + vec3(b.x, 0.0, b.y) * t.y + vec3(d.x, d.y, 0.0) * t.z;
	float g = texture(bruit, p.xz / 3.1 + p.y * 0.07).r;
	float haut = smoothstep(dessus, dessus + 0.15, normalize(nm).y + (g - 0.5) * 0.6);
	c = mix(c * teinte * (0.75 + 0.5 * g), texture(neige, p.xz / 3.0).rgb * neige_teinte, haut);
	ALBEDO = c * (1.0 - clamp(COLOR.g, 0.0, 0.92));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n + r * relief * (1.0 - haut * 0.7), 0.0)).xyz);
	ROUGHNESS = mix(rugueux, 0.88, haut);
	METALLIC = metal * (1.0 - haut);
	SPECULAR = 0.35;
}
