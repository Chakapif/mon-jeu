shader_type spatial;
// La pierre d'une météorite : roche noircie, dont le creux couve encore. « feu » : 1 en
// tombant, le devant blanchit de chaleur ; 0 pour un éclat au sol.
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D roche : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float feu = 0.0;

varying vec3 ici;
varying vec3 vers;

void vertex() {
	ici = VERTEX;
	vers = NORMAL;
}

void fragment() {
	vec3 poids = pow(abs(normalize(vers)), vec3(4.0));
	poids /= poids.x + poids.y + poids.z;
	vec3 pierre = texture(roche, ici.zy * 0.55).rgb * poids.x + texture(roche, ici.xz * 0.55).rgb * poids.y
			+ texture(roche, ici.xy * 0.55).rgb * poids.z;
	float gros = texture(bruit, ici.zy * 0.35).r * poids.x + texture(bruit, ici.xz * 0.35).r * poids.y
			+ texture(bruit, ici.xy * 0.35).r * poids.z;
	float fin = texture(bruit, ici.zy * 1.3).b * poids.x + texture(bruit, ici.xz * 1.3).b * poids.y
			+ texture(bruit, ici.xy * 1.3).b * poids.z;
	float creux = smoothstep(0.62, 0.30, gros * 0.65 + fin * 0.35);
	ALBEDO = pierre * mix(0.42, 0.16, creux) * vec3(0.95, 0.92, 0.9);
	ROUGHNESS = 1.0;
	float braise = creux * creux * feu;
	float tranche = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0) * feu;
	EMISSION = vec3(1.0, 0.30, 0.05) * (braise * 2.6 + tranche * 0.7) + vec3(1.0, 0.75, 0.4) * pow(braise, 3.0) * 2.0;
}
