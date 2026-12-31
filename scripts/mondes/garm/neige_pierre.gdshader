shader_type spatial;
// La pierre d'une ville morte sous la neige : la neige tient sur ce qui regarde le ciel. En mètres du monde.
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float metres = 5.0;
uniform vec3 teinte : source_color = vec3(0.80, 0.80, 0.80);
uniform float neige = 0.62;      // 0 : pierre nue ; 1 : tout est blanc
uniform float dalles = 0.0;      // m : côté d'une grande dalle ; 0, pas de joints
uniform bool que_neige = false;
// Entre la caméra et le héros, fondu_arbres.gd la troue en trame de points : entière au-delà de
// « distance_fade_max_distance », « distance_fade_reste » tout près. 0 et 0 : jamais trouée.
uniform float distance_fade_min_distance = 0.0;
uniform float distance_fade_max_distance = 0.0;
uniform float distance_fade_reste = 0.0;
varying vec3 m;
varying vec3 nm;
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float b(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
float n(vec2 p) { return b(p) * 0.5 + b(p * 2.1 + 7.0) * 0.28 + b(p * 4.7 + 3.0) * 0.14 + b(p * 11.0) * 0.08; }
void vertex() { m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; nm = normalize(MODEL_NORMAL_MATRIX * NORMAL); }
void fragment() {
	if (distance_fade_max_distance > distance_fade_min_distance && fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))))
			> mix(distance_fade_reste, 1.0, smoothstep(distance_fade_min_distance, distance_fade_max_distance, length(VERTEX)))) discard;
	vec3 g = normalize(nm); vec3 a = abs(g); vec2 uv = a.y > 0.6 ? m.xz : (a.x > a.z ? m.zy : m.xy); uv = uv / metres * vec2(1.0, -1.0);
	vec3 brut = texture(image, uv).rgb; vec3 pierre = mix(vec3(dot(brut, vec3(0.4, 0.45, 0.15))), brut, 0.18) * 1.5 * teinte * mix(0.62, 1.12, n(m.xz * 0.09 + m.y * 0.13));
	float haut = g.y;
	float joint = 0.0;
	if (dalles > 0.0 && haut > 0.6) { vec2 c = m.xz / dalles; c.x += 0.5 * mod(floor(c.y), 2.0); vec2 d = abs(fract(c) - 0.5); joint = smoothstep(0.485, 0.497, max(d.x, d.y));
		pierre *= mix(0.8, 1.15, h(floor(c))) * (1.0 - 0.65 * joint); }
	float tas = n(m.xz * 0.16) * 0.75 + n(m.xz * 1.3 + m.y) * 0.25;
	float couvre = smoothstep(0.35, 0.75, haut + (tas - 0.5) * 0.7) * smoothstep(1.0 - neige - 0.06, 1.0 - neige + 0.1, tas + 0.18 * joint);
	if (que_neige) couvre = 1.0;
	couvre = max(couvre, 0.35 * smoothstep(0.62, 0.8, n(m.xz * 0.5 + m.y * 0.6)) * step(haut, 0.6));
	vec3 blanc = mix(vec3(0.42, 0.46, 0.52), vec3(0.64, 0.67, 0.71), n(m.xz * 0.35 + m.y * 0.2));
	ALBEDO = mix(pierre, blanc, couvre);
	ROUGHNESS = mix(0.9, 0.7, couvre); SPECULAR = 0.25;
	float e = 0.12; float r0 = n(m.xz * 1.1); vec2 pente = vec2(n((m.xz + vec2(e, 0)) * 1.1) - r0, n((m.xz + vec2(0, e)) * 1.1) - r0) / e;
	vec3 bosse = normalize(g + vec3(-pente.x, 0.0, -pente.y) * 0.45 * couvre * step(0.3, haut));
	vec3 tx = texture(relief, uv).rgb * 2.0 - 1.0;
	bosse = normalize(bosse + (a.y > 0.6 ? vec3(tx.x, 0, tx.y) : (a.x > a.z ? vec3(0, tx.y, tx.x) : vec3(tx.x, tx.y, 0))) * 0.8 * (1.0 - couvre));
	NORMAL = normalize((VIEW_MATRIX * vec4(bosse, 0.0)).xyz);
}
