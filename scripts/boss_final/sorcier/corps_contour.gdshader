shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never, shadows_disabled;
// Un filet de lumière sur la silhouette du Sorcier, de la même épaisseur à toute distance : de
// loin, sur le noir, on lit encore ses gestes. Tout autour, ou d'un côté seulement, comme un
// contre-jour qui s'efface de près (« allures » de corps_sorcier.json).

uniform vec3 vif : source_color = vec3(0.66, 0.73, 0.84);  // les forces qui le déchirent la changent
uniform float force = 0.8;      // 1 : opaque. Posé, pas ajouté : il se voit aussi sur un sol clair
uniform float epaisseur = 1.7;  // en points, pour une image de 720 lignes
uniform float recul = 0.45;     // mètres, à sa taille de départ : le filet passe derrière lui, il
                                // borde sa silhouette sans dessiner de traits sur son armure
uniform float bas = -1.0;
uniform float d_un_cote = 0.0;  // 1 : il vient d'en haut et d'un côté

#include "avale.gdshaderinc"

const vec2 D_OU = vec2(-0.42, 0.91);  // d'où vient la lumière, à l'écran
varying float eclaire;

void vertex() {
	vec4 ici = MODELVIEW_MATRIX * vec4(etirer(VERTEX), 1.0);
	vec3 vers = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float un_point = 2.0 * -ici.z / (abs(PROJECTION_MATRIX[1][1]) * 720.0);
	eclaire = mix(0.22, 1.0, smoothstep(-0.5, 0.7, dot(vers.xy, D_OU)));
	// En tailles de Sorcier : à moins de trois fois sa hauteur de départ, il s'efface presque.
	eclaire *= mix(0.2, 1.0, smoothstep(2.5, 6.0, -ici.z / length(MODEL_MATRIX[1].xyz)));
	eclaire = mix(1.0, eclaire, d_un_cote);
	ici.xyz += vers * un_point * epaisseur;
	ici.xyz *= 1.0 + recul * length(MODEL_MATRIX[1].xyz) / length(ici.xyz);
	POSITION = PROJECTION_MATRIX * ici;
}

void fragment() {
	// Rien autour d'un bas effiloché : il n'a plus de bord.
	if (bas > -0.5 && UV2.y < bas) {
		discard;
	}
	ALBEDO = vif;
	ALPHA = force * eclaire;
}
