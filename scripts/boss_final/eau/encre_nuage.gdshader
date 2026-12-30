shader_type spatial;
// L'encre qui gagne : un nuage épais aux volutes qui roulent, sans bord net. Posé sur une
// boule d'un mètre, que le nœud agrandit ; il ne la dépasse jamais. Dedans, on n'y voit rien.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 encre : source_color = vec3(0.0, 0.0, 0.02);
uniform vec3 clair : source_color = vec3(0.07, 0.08, 0.15);  // là où le jour prend une volute
varying vec3 sens;
varying float dedans;  // la caméra est avalée : de 0 à 1

// Le même bruit vu de trois côtés : ni couture ni pôle.
float volutes(vec3 p, float serre, float va) {
	vec3 w = p * p;
	vec3 q = p * serre + vec3(0.0, -TIME * va, TIME * va * 0.6);
	return textureLod(bruit, q.yz, 1.0).r * w.x + textureLod(bruit, q.zx + 0.37, 1.0).r * w.y
		+ textureLod(bruit, q.xy + 0.71, 1.0).r * w.z;
}

void vertex() {
	sens = normalize(VERTEX);
	dedans = 1.0 - smoothstep(0.6, 1.0, distance(CAMERA_POSITION_WORLD, NODE_POSITION_WORLD) / length(MODEL_MATRIX[0].xyz));
	// Des bosses et des creux : la silhouette bouillonne.
	VERTEX *= 1.0 - 0.45 * (1.0 - smoothstep(0.25, 0.75, volutes(sens, 0.55, 0.05)));
}

void fragment() {
	vec3 p = normalize(sens);
	float gros = volutes(p, 0.7, 0.05);
	float fin = volutes(p, 2.3, 0.09);
	float matiere = gros * 0.65 + fin * 0.35;
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	// De dehors, le bord s'effiloche ; de dedans, le même noir partout.
	float dehors = smoothstep(0.12, 0.62, face + (matiere - 0.5) * 1.1);
	float jour = smoothstep(0.5, 0.8, matiere) * (0.35 + 0.65 * smoothstep(-0.4, 1.0, p.y));
	ALBEDO = mix(encre, clair, FRONT_FACING ? jour : jour * 0.4);
	ALPHA = FRONT_FACING ? 0.94 * dehors : 0.8 * dedans;
}
