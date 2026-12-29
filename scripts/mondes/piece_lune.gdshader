shader_type spatial;
// Le pont et les sabres : une matière scannée posée en volume, sans dépliage. Point rouge : métal ;
// point vert : creux sombre. Va aussi pour des centaines de sabres d'un coup (MultiMesh) : tout ce
// qui dépend de la place de chacun est calculé dans vertex().
uniform sampler2D corps : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D corps_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D fer : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bruit : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte = vec3(1.0);
uniform vec3 fer_teinte = vec3(1.0);
uniform float metres = 2.2;
uniform float fer_metres = 0.9;
uniform float rugueux = 0.62;
uniform float fer_rugueux = 0.35;
uniform float fer_metal = 0.5;
uniform float relief = 1.0;
uniform float creux = 0.95;
varying vec3 q;
varying vec3 no;
varying vec3 p;
varying mat3 tourne;

void vertex() {
	vec3 t = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	// Un sabre arraché est réduit à rien : pas de division par zéro.
	t = max(t, vec3(0.0001));
	q = VERTEX * t + fract(MODEL_MATRIX[3].xyz * 0.37) * 7.0;
	no = NORMAL;
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tourne = mat3(MODEL_MATRIX[0].xyz / t.x, MODEL_MATRIX[1].xyz / t.y, MODEL_MATRIX[2].xyz / t.z);
}

void fragment() {
	vec3 n = normalize(no);
	vec3 t = pow(abs(n), vec3(6.0));
	t /= t.x + t.y + t.z;
	float m = smoothstep(0.35, 0.65, COLOR.r);
	vec3 c = vec3(0.0);
	vec3 r = vec3(0.0);
	if (m < 0.99) {
		c = (texture(corps, q.zy / metres).rgb * t.x + texture(corps, q.xz / metres).rgb * t.y + texture(corps, q.xy / metres).rgb * t.z) * teinte;
		vec3 a = texture(corps_relief, q.zy / metres).rgb * 2.0 - 1.0;
		vec3 b = texture(corps_relief, q.xz / metres).rgb * 2.0 - 1.0;
		vec3 d = texture(corps_relief, q.xy / metres).rgb * 2.0 - 1.0;
		r = (vec3(0.0, a.y, a.x) * t.x + vec3(b.x, 0.0, b.y) * t.y + vec3(d.x, d.y, 0.0) * t.z) * relief * (1.0 - m);
	}
	if (m > 0.01) {
		vec3 f = texture(fer, q.zy / fer_metres).rgb * t.x + texture(fer, q.xz / fer_metres).rgb * t.y + texture(fer, q.xy / fer_metres).rgb * t.z;
		c = mix(c, f * fer_teinte, m);
	}
	c *= 0.78 + 0.44 * texture(bruit, p.zy / 9.0 + p.xx / 13.0).r;
	ALBEDO = c * (1.0 - clamp(COLOR.g * creux, 0.0, 0.92));
	NORMAL = normalize((VIEW_MATRIX * vec4(tourne * normalize(n + r), 0.0)).xyz);
	ROUGHNESS = mix(rugueux, fer_rugueux, m);
	METALLIC = m * fer_metal;
	SPECULAR = 0.4;
}
