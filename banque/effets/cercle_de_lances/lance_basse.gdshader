// Les lances du cercle : elles labourent le sol en avançant, sans jamais dépasser la
// hauteur à sauter. INSTANCE_CUSTOM : angle, place dans l'épaisseur, tirage, rang.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(1.0, 0.12, 0.2);
uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);
uniform vec3 roche : source_color = vec3(0.06, 0.055, 0.075);
uniform float rayon = 5.0;
uniform float rayon_max = 9.0;
uniform float hauteur = 0.8;
uniform float epaisseur = 0.4;
uniform float force = 1.0;

varying float haut;
varying float face;
varying vec2 grain;

void vertex() {
	vec2 sens = vec2(cos(INSTANCE_CUSTOM.x * TAU), sin(INSTANCE_CUSTOM.x * TAU));
	// Autant de lances au mètre quand il se resserre : les autres rentrent sous terre.
	float la = smoothstep(0.0, 0.06, max(rayon / rayon_max, 0.12) - INSTANCE_CUSTOM.w);
	float machoire = abs(sin(TIME * mix(5.0, 9.0, INSTANCE_CUSTOM.z) + INSTANCE_CUSTOM.z * 20.0));
	float sortie = la * force * mix(0.55, 1.0, machoire);
	vec3 p = VERTEX;
	haut = p.y;
	p.xz *= 2.1;
	p.xz -= sens * p.y * 0.25;            // penchées vers le milieu
	p *= hauteur;
	p.y -= (1.0 - sortie) * hauteur * 1.02;
	float r = max(rayon + INSTANCE_CUSTOM.y * epaisseur * 0.7, 0.0);
	VERTEX = p + vec3(sens.x * r, 0.0, sens.y * r);
	face = CUSTOM0.w;
	grain = UV * 0.6 + INSTANCE_CUSTOM.z * 5.0;
}

void fragment() {
	float n = texture(bruit, grain).r;
	float rase = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = roche * mix(0.6, 1.8, face * 0.6 + n * 0.4);
	ROUGHNESS = 0.35 + n * 0.35;
	SPECULAR = 0.6;
	EMISSION = magie * rase * 0.12 + couleur * (pow(clamp(haut, 0.0, 1.0), 6.0) * 0.5 + exp(-max(haut, 0.0) * 9.0) * 1.1);
}
