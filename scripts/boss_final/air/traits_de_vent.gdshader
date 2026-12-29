// Les filets de vent, dans l'air : ils filent loin du Griffon ; contre un mur, ils giclent
// vers le haut et meurent. Aucun ne passe derrière. Un par instance, INSTANCE_CUSTOM :
// angle en radians, où un mur l'arrête (mètres), départ, tirage.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 poudre : source_color = vec3(0.8, 0.82, 0.8);
uniform float portee = 34.0;
uniform float force = 0.0;

varying float vif;
varying float cote;

vec3 ou(vec4 t, float r) {
	float bute = t.y - 0.4;
	float monte = max(r - (bute - 0.9), 0.0);
	float loin = min(r, bute);
	float haut = mix(0.15, 2.4, pow(fract(t.w * 13.7), 1.7)) + 0.16 * sin(r * 0.8 + t.z * 40.0) + 0.75 * monte * monte;
	return vec3(cos(t.x) * loin, haut, sin(t.x) * loin);
}

void vertex() {
	vec4 t = INSTANCE_CUSTOM;
	float long = mix(2.5, 6.0, t.w);
	float tour = portee + long;
	float tete = fract(t.z + TIME * mix(18.0, 32.0, fract(t.w * 7.3)) / tour) * tour;
	float r = tete - long * (1.0 - UV.x);
	vec3 ici = (MODELVIEW_MATRIX * vec4(ou(t, r), 1.0)).xyz;
	vec3 apres = (MODELVIEW_MATRIX * vec4(ou(t, r + 0.2), 1.0)).xyz;
	vec3 travers = normalize(cross(apres - ici, ici) + vec3(0.0001));
	cote = UV.y * 2.0 - 1.0;
	// Plus il est loin, plus il est large : jamais moins d'un pixel ou presque.
	float large = max(mix(0.025, 0.06, fract(t.w * 3.1)), 0.0016 * length(ici));
	vif = force * sin(PI * UV.x) * smoothstep(2.0, 6.0, r) * (1.0 - smoothstep(portee - 4.0, portee, r))
		* (1.0 - smoothstep(0.3, 1.8, r - (t.y - 1.3))) * smoothstep(1.0, 4.0, length(ici));
	POSITION = PROJECTION_MATRIX * vec4(ici + travers * cote * large, 1.0);
}

void fragment() {
	float a = (1.0 - cote * cote) * vif * 0.75;
	ALBEDO = poudre * a;
	ALPHA = a;
}
