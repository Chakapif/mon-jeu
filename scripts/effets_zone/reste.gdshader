// Ce que le coup laisse au sol : le bord d'un trou qui rougeoie puis refroidit, ou trois
// entailles de griffe qui s'effacent.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(1.0, 0.16, 0.12);
uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);
uniform vec4 bords[48];       // un plan par bord : normale (x, z), distance, n° de zone
uniform int nombre = 0;
uniform bool par_morceaux = false;  // le bord est irrégulier : le maillage le mesure (UV2)
uniform vec2 origine;
uniform float portee = 10.0;
uniform float reste_s = 1.0;
uniform float age = 0.0;      // secondes depuis le coup
uniform bool griffes = false;

varying vec2 place;
varying float au_bord;

void vertex() {
	place = VERTEX.xz;
	au_bord = UV2.x;
}

// Mètres jusqu'au bord de la zone, négatif dehors.
float jusqu_au_bord(vec2 p) {
	float zone = -1e6;
	float ici = 1e6;
	for (int i = 0; i < nombre; i++) {
		ici = min(ici, bords[i].z - dot(bords[i].xy, p));
		if (i == nombre - 1 || bords[i + 1].w != bords[i].w) {
			zone = max(zone, ici);
			ici = 1e6;
		}
	}
	return zone;
}

void fragment() {
	float froid = 1.0 - clamp(age / reste_s, 0.0, 1.0);
	vec4 fin = texture(bruit, place * 0.55);
	if (griffes) {
		vec2 vers = place - origine;
		float bande = abs(vers.x + 0.12 * vers.y * vers.y / portee);
		float ongle = min(bande, abs(bande - portee * 0.32));
		float bout = 1.0 - smoothstep(portee * 0.45, portee * 0.85, abs(vers.y));
		float marque = (1.0 - smoothstep(0.0, 0.05 + 0.09 * bout, ongle)) * step(0.01, bout);
		ALBEDO = couleur * marque * froid * froid * 0.8;
		ALPHA = marque * 0.85 * froid;
	} else {
		float ronge = max(par_morceaux ? -au_bord : -jusqu_au_bord(place), 0.0) + (fin.r - 0.5) * 0.22;
		float braise = exp(-max(ronge, 0.0) * 16.0) * froid * froid;
		ALBEDO = (mix(couleur, magie, 0.35) + vec3(0.35, 0.2, 0.1) * froid) * braise * (0.3 + 1.7 * fin.b);
		ALPHA = clamp(0.85 * (1.0 - smoothstep(0.05, 0.5, ronge)) * smoothstep(0.0, 0.35, froid) * (0.4 + 0.9 * fin.r), 0.0, 1.0);
	}
}
