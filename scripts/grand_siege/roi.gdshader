shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Le roi à cheval : son corps et ses images, sauf sa cape. Elle est cousue raide au modèle : ici elle
// se reconnaît à son rouge, se pose sur la croupe du cheval à l'arrêt et claque derrière lui au galop.
// Elle est teinte en laine claire, boueuse en bas : de loin, la nuit, on ne suit qu'elle.

uniform sampler2D couleur : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D metal : filter_linear_mipmap, repeat_enable;
uniform float vent = 0.0;       // 0 : arrêté, 1 : au galop
uniform float horloge = 0.0;
uniform float epaule = 1.42;    // m, dans le modèle : là où la cape est tenue
uniform float croupe = 0.98;    // m : en dessous, elle se couche sur le cheval
uniform vec3 laine = vec3(0.27, 0.25, 0.215);
uniform vec3 boue = vec3(0.060, 0.043, 0.028);

varying float pend;             // m de cape au-dessous de l'épaule
varying vec3 repos;             // sa place avant le vent, pour que l'usure reste collée à elle

float alea(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float bruit(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(alea(i), alea(i + vec3(1, 0, 0)), f.x), mix(alea(i + vec3(0, 1, 0)), alea(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(alea(i + vec3(0, 0, 1)), alea(i + vec3(1, 0, 1)), f.x), mix(alea(i + vec3(0, 1, 1)), alea(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float rouge(vec3 c) {
	return smoothstep(0.50, 0.72, (c.r - max(c.g, c.b)) / max(c.r, 0.02)) * smoothstep(0.03, 0.10, c.r);
}

void vertex() {
	pend = max(epaule - VERTEX.y, 0.0);
	repos = VERTEX;
	float etoffe = rouge(textureLod(couleur, UV, 2.0).rgb) * smoothstep(0.02, -0.10, VERTEX.z);
	if (etoffe > 0.0) {
		vec3 p = VERTEX;
		float bas = max(croupe - p.y, 0.0);
		p.y = max(p.y, croupe) - bas * 0.22;   // couchée sur la croupe
		p.z -= bas * 0.95;
		float libre = clamp(pend / 1.25, 0.0, 1.0);
		float t = horloge * (2.0 + 7.5 * vent);
		float onde = sin(t - pend * 5.5 + p.x * 2.0) + 0.5 * sin(t * 1.7 + p.x * 7.0);
		p.y += vent * libre * (0.42 + 0.13 * onde) + (1.0 - vent) * libre * 0.012 * onde;
		p.x += libre * 0.05 * (0.2 + vent) * sin(t * 0.8 - pend * 4.0);
		VERTEX = mix(VERTEX, p, etoffe);
		NORMAL = normalize(NORMAL + etoffe * libre * vent * vec3(0.0, 0.35 * cos(t - pend * 5.5), 0.0));
	}
}

void fragment() {
	vec3 c = texture(couleur, UV).rgb;
	vec3 m = texture(metal, UV).rgb;
	float etoffe = rouge(c);
	float clair = dot(c, vec3(0.5, 0.3, 0.2)) * 2.6;
	float gros = bruit(repos * vec3(5.0, 4.0, 5.0));
	float fin = bruit(repos * 46.0);
	float trame = bruit(repos * vec3(120.0, 22.0, 120.0));
	// Les plis partent de l'épaule et s'ouvrent vers le bas.
	float pli = 0.5 + 0.5 * sin(repos.x / (0.16 + 0.10 * pend) * 7.0 + 2.5 * gros);
	float creux = smoothstep(0.05, 0.5, pend);
	float sale = smoothstep(0.45, 1.20, pend + 0.50 * (gros - 0.5) + 0.25 * (fin - 0.5));
	vec3 tissu = laine * (0.45 + clair) * (0.62 + 0.50 * gros) * (0.74 + 0.42 * trame) * mix(1.0, 0.42 + 0.72 * pli, creux);
	tissu = mix(tissu, boue * (0.6 + 0.8 * fin), sale * 0.88);
	ALBEDO = mix(c * 0.85, tissu, etoffe);
	METALLIC = m.b * (1.0 - etoffe);
	ROUGHNESS = mix(m.g, 0.94, etoffe);
	SPECULAR = mix(0.5, 0.15, etoffe);
	NORMAL_MAP = texture(relief, UV).rgb;
}
