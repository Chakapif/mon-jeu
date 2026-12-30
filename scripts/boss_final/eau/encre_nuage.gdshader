shader_type spatial;
// L'encre qui gagne : un nuage épais aux volutes qui roulent, sans bord net. Posé sur une
// boule d'un mètre, que le nœud agrandit ; il ne la dépasse jamais. Dedans, on n'y voit rien.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 encre : source_color = vec3(0.0, 0.0, 0.02);
uniform vec3 clair : source_color = vec3(0.07, 0.08, 0.15);  // là où le jour prend une volute
varying vec3 sens;
// De 0 à 1 : la caméra va être avalée. C'est fini juste avant la vraie taille de la boule, pour
// ne jamais cacher plus longtemps qu'elle.
varying float dedans;

// Le même bruit vu de trois côtés : ni couture ni pôle.
float volutes(vec3 p, float serre, float va, float flou) {
	vec3 w = p * p;
	vec3 q = p * serre + vec3(0.0, -TIME * va, TIME * va * 0.6);
	return textureLod(bruit, q.yz, flou).r * w.x + textureLod(bruit, q.zx + 0.37, flou).r * w.y
		+ textureLod(bruit, q.xy + 0.71, flou).r * w.z;
}

void vertex() {
	sens = normalize(VERTEX);
	dedans = 1.0 - smoothstep(1.01, 1.08, distance(CAMERA_POSITION_WORLD, NODE_POSITION_WORLD) / length(MODEL_MATRIX[0].xyz));
	// De larges bosses, douces : plus serrées, la peau se plierait en éclats.
	VERTEX *= 1.0 - 0.22 * (1.0 - smoothstep(0.35, 0.65, volutes(sens, 0.3, 0.04, 5.0)));
}

void fragment() {
	vec3 p = normalize(sens);
	float gros = volutes(p, 0.45, 0.04, 3.0);
	float fin = volutes(p, 1.3, 0.07, 1.0);
	float matiere = gros * 0.65 + fin * 0.35;
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	// De dehors, le bord s'effiloche ; de dedans, le même noir partout.
	float dehors = smoothstep(0.08, 0.6, face * (0.35 + 1.5 * matiere));
	float jour = smoothstep(0.5, 0.8, matiere) * (0.35 + 0.65 * smoothstep(-0.4, 1.0, p.y));
	ALBEDO = mix(encre, clair, FRONT_FACING ? jour : jour * 0.4);
	// Jamais plus noir ni plus longtemps qu'une boule unie : on a ce temps-là pour tout retenir.
	ALPHA = 0.8 * (FRONT_FACING ? dehors * (1.0 - dedans) : dedans);
}
