// Des plumes de charbon, et le feu entre elles. L'image des braises donne la chaleur de chaque
// point (0 à 1) ; ses couleurs viennent du combat : « bord » tiède, « couleur » vif.

uniform sampler2D plumage : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D braises : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 bord : source_color = vec3(0.88, 0.16, 0.03);
uniform vec3 couleur : source_color = vec3(1.0, 0.66, 0.23);
uniform float force = 2.2;
/// 1 : comme d'habitude. Le souffle et les coups reçus l'attisent.
uniform float attise = 1.0;
/// 0 : entier. 1 : il ne reste rien de lui.
uniform float consume : hint_range(0.0, 1.0) = 0.0;
uniform float opacite : hint_range(0.0, 1.0) = 1.0;

float hasard(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float nuage(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x),
		mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), f.x), f.y);
}

// L'inverse du dégradé peint dans l'image par l'outil qui l'a faite.
float chaleur(vec3 feu) {
	if (feu.g > 0.24) {
		return 0.66 + clamp((feu.g - 0.24) / 0.34, 0.0, 1.0) * 0.34;
	}
	if (feu.r > 0.52) {
		return 0.40 + (feu.r - 0.52) / 0.48 * 0.26;
	}
	return feu.r > 0.10 ? 0.18 + (feu.r - 0.10) / 0.42 * 0.22 : feu.r * 1.8;
}

vec3 teinte(float c) {
	vec3 vive = mix(bord, couleur, 0.6);
	vec3 t = mix(vec3(0.0), bord * 0.14, clamp(c / 0.18, 0.0, 1.0));
	t = mix(t, bord * 0.7, clamp((c - 0.18) / 0.22, 0.0, 1.0));
	t = mix(t, vive, clamp((c - 0.40) / 0.26, 0.0, 1.0));
	return mix(t, mix(couleur, vec3(1.0), 0.15), clamp((c - 0.66) / 0.34, 0.0, 1.0));
}

#ifdef REFLET
varying vec3 ici;

void vertex() {
	ici = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float c = chaleur(texture(braises, UV).rgb);
	// La chaleur de l'air trouble l'image : elle se défait par taches, jamais en entier.
	float trouble = nuage(ici.xz * 1.6 + vec2(TIME * 0.5, -TIME * 0.4)) * 0.65 + nuage(ici.xz * 5.0 - TIME * 0.7) * 0.35;
	// Le dessin des plumes, repris en braise : sans lui, ce serait une silhouette découpée.
	float plume = smoothstep(0.02, 0.34, dot(texture(plumage, UV).rgb, vec3(0.33)));
	ALBEDO = mix(bord * 0.35, mix(bord, couleur, 0.75), plume) + mix(couleur, vec3(1.0), 0.3) * c;
	ALPHA = clamp(opacite * (0.30 + 0.34 * plume + 0.32 * smoothstep(0.25, 0.7, trouble) + 0.5 * c), 0.0, 1.0);
}
#else
void fragment() {
	float c = chaleur(texture(braises, UV).rgb);
	// Le vent court sur les braises : elles rougissent et retombent, jamais toutes ensemble.
	c *= mix(0.72, 1.12, nuage(UV * 11.0 + vec2(TIME * 0.5, -TIME * 0.35))) * attise;
	if (consume > 0.0) {
		float reste = nuage(UV * 17.0) * 0.6 + nuage(UV * 53.0) * 0.4;
		float mange = consume * 1.15 - reste;
		if (mange > 0.0) {
			discard;
		}
		c = max(c, smoothstep(-0.22, 0.0, mange));
	}
	ALBEDO = texture(plumage, UV).rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	EMISSION = teinte(clamp(c, 0.0, 1.0)) * force * mix(1.0, attise, 0.5);
#ifdef FANTOME
	ALPHA = opacite;
#endif
}
#endif
