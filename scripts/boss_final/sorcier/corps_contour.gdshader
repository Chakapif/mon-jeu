shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never, shadows_disabled;
// Un filet de lumière violette autour du Sorcier, de la même épaisseur à toute distance :
// de loin, sur le noir, on lit encore ses gestes.

uniform vec3 vif : source_color = vec3(0.7, 0.42, 1.0);
uniform float force = 0.8;      // 1 : opaque. Posé, pas ajouté : il reste violet sur un sol clair
uniform float epaisseur = 1.7;  // en points, pour une image de 720 lignes
uniform float recul = 0.45;     // mètres, à sa taille de départ : le filet passe derrière lui, il
                                // borde sa silhouette sans dessiner de traits sur son armure
uniform float bas = -1.0;

void vertex() {
	vec4 ici = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 vers = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float un_point = 2.0 * -ici.z / (abs(PROJECTION_MATRIX[1][1]) * 720.0);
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
	ALPHA = force;
}
