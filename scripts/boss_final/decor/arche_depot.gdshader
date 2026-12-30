shader_type spatial;
render_mode cull_disabled;
// Ce que chaque esprit a laissé sur son arche : plumes, glaçons, braises, sable ou éclats.
// COLOR.r : un hasard par morceau ; COLOR.g : 0 au pied, 1 au bout.

uniform int genre = 0;           // 0 plumes, 1 glaçons, 2 braises, 3 sable, 4 éclats
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(0.6);
uniform vec3 bout : source_color = vec3(0.2);
uniform vec3 veille : source_color = vec3(0.0);      // comme sur la pierre
uniform float eveil = 0.0;       // l'arche s'allume : les braises reprennent un peu

varying vec3 ici;

void vertex() {
	ici = VERTEX;
	if (genre == 0) {            // un souffle dans les plumes
		VERTEX += NORMAL * sin(TIME * 1.3 + COLOR.r * 40.0) * 0.05 * COLOR.g * COLOR.g;
	}
}

void fragment() {
	vec4 b = texture(bruit, ici.xy * 0.6 + ici.z * 0.37 + COLOR.r);
	vec3 c = mix(couleur, bout, COLOR.g) * (0.72 + 0.5 * COLOR.r);
	ROUGHNESS = 0.9;
	SPECULAR = 0.3;
	if (genre == 0) {
		float bord = abs(UV.x - 0.5) * 2.0;
		float barbes = texture(bruit, vec2(UV.y * 2.2 - bord * 0.35, COLOR.r)).a;
		float barres = smoothstep(0.35, 0.65, sin((UV.y - bord * 0.12) * 26.0 + COLOR.r * 6.0) * 0.5 + 0.5) * smoothstep(0.25, 0.6, UV.y);
		c = mix(c, bout * 0.6, barres * 0.7) * (0.75 + 0.5 * barbes);
		c = mix(c, vec3(0.42, 0.38, 0.30), smoothstep(0.10, 0.03, bord));       // le tuyau
		if (bord > 0.62 + 0.55 * barbes + 0.2 * step(UV.y, 0.9)) {
			discard;
		}
	} else if (genre == 1) {
		c *= 0.75 + 0.6 * b.a;
		ROUGHNESS = 0.18;
		SPECULAR = 0.7;
	} else if (genre == 2) {
		float cendre = smoothstep(0.35, 0.9, COLOR.g) * b.a * 0.8;
		c = mix(couleur * (0.5 + b.b), bout, cendre);
		float fente = smoothstep(0.45, 0.9, b.r) * (1.0 - COLOR.g * 0.7);
		EMISSION = vec3(0.95, 0.19, 0.03) * fente * (0.75 + 0.30 * sin(TIME * 0.8 + COLOR.r * 30.0)) * (1.0 + 2.5 * eveil);
	} else if (genre == 3) {
		c *= 0.36 + 0.34 * texture(bruit, ici.xz * vec2(0.9, 0.25)).b + 0.06 * sin(ici.x * 16.0 + ici.z * 7.0 + b.b * 5.0) * COLOR.g;
		// Son pied s'effiloche et se mêle à la poussière grise de la dalle.
		float pied = COLOR.g + (texture(bruit, ici.xz * 0.8).r - 0.5) * 0.30;
		if (pied < 0.02) {
			discard;
		}
		c = mix(vec3(0.17, 0.165, 0.18), c, smoothstep(0.02, 0.38, pied));
	} else {
		c = mix(couleur, bout, smoothstep(0.55, 1.0, COLOR.g + (b.b - 0.5) * 0.5));
		ROUGHNESS = 0.14;
		SPECULAR = 0.8;
	}
	ALBEDO = c;
	EMISSION += veille * c * 0.22;
}
