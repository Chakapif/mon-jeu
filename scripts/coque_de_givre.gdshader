shader_type spatial;
// Le bouclier magique de l'arbre de talents (signes_talents.gd) : une coque de plaques
// de glace. Chaque plaque connaît son centre (COLOR.rgb) et un nombre au hasard
// (COLOR.a) : elles s'assemblent, tremblent sous un coup, puis volent en éclats.
// UV : distance aux bords de la plaque ; UV2 : où lire le dessin du givre.
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D givre : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(0.50, 0.66, 0.76);
uniform float leve = 1.0;     // 0 : rien, 1 : toutes les plaques en place
uniform float coup = 0.0;     // 1 : un coup vient de frapper
uniform float fin = 0.0;      // 1 : elle va céder, les fentes s'ouvrent
uniform float eclate = 0.0;   // secondes depuis qu'elle a éclaté
uniform float force = 1.0;    // vitesse des éclats
uniform float efface = 0.8;   // secondes avant que les éclats aient disparu

varying float v_part;

mat3 tour(vec3 axe, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	vec3 a = normalize(axe);
	return mat3(c + a * a.x * (1.0 - c) + vec3(0.0, a.z, -a.y) * s,
			c * vec3(0.0, 1.0, 0.0) + a * a.y * (1.0 - c) + vec3(-a.z, 0.0, a.x) * s,
			c * vec3(0.0, 0.0, 1.0) + a * a.z * (1.0 - c) + vec3(a.y, -a.x, 0.0) * s);
}

void vertex() {
	vec3 centre = COLOR.rgb * 2.0 - 1.0;
	float hasard = COLOR.a;
	v_part = smoothstep(hasard * 0.6, hasard * 0.6 + 0.4, leve);
	vec3 ici = (VERTEX - centre) * v_part * (1.0 - 0.10 * fin);
	mat3 tourne = tour(vec3(hasard - 0.5, centre.z, -centre.x + 0.01), eclate * (4.0 + 9.0 * hasard) * force);
	vec3 tremble = 0.02 * fin * sin(TIME * 40.0 + hasard * 60.0) * centre;
	vec3 loin = centre * (0.5 * (1.0 - v_part) + 0.10 * coup * hasard)
			+ centre * eclate * (1.6 + 2.6 * hasard) * force - vec3(0.0, 3.6, 0.0) * eclate * eclate;
	VERTEX = centre + tourne * ici + tremble + loin;
	NORMAL = tourne * NORMAL;
}

void fragment() {
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	float biais = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 2.5);
	float bord = 1.0 - smoothstep(0.0, 0.05 + 0.05 * fin, min(UV.x, min(UV.y, 1.0 - UV.x - UV.y)));
	float dessin = texture(givre, UV2).r;
	vec3 teinte = mix(couleur, vec3(0.90, 0.96, 1.0), clamp(bord * 0.8 + dessin * 0.35 + coup * 0.5, 0.0, 1.0));
	ALBEDO = teinte;
	ROUGHNESS = 0.18;
	SPECULAR = 0.7;
	EMISSION = teinte * (0.12 + 0.35 * bord + 0.9 * coup);
	ALPHA = clamp(0.07 + 0.14 * dessin + 0.42 * biais + 0.40 * bord + 0.25 * coup, 0.0, 0.92)
			* v_part * (1.0 - smoothstep(efface * 0.4, efface, eclate));
}
