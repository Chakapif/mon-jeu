shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, blend_mix;
// Le voile de la barrière du néant : une fumée noire déchirée, que des éclairs parcourent. On
// voit le Sorcier au travers. Quand elle devient à parer, ses déchirures s'ouvrent sur de l'or.
// La sphère fait 1 m de rayon : barriere_neant.gd la met à la taille du corps.

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 noir : source_color = vec3(0.045, 0.03, 0.075);
uniform vec3 violet : source_color = vec3(0.42, 0.18, 0.82);
uniform vec3 eclair : source_color = vec3(0.70, 0.42, 1.0);
uniform vec3 or : source_color = vec3(0.95, 0.81, 0.56);
uniform vec3 or_clair : source_color = vec3(1.0, 0.95, 0.85);
uniform float tourne = 0.0;                       // le chemin parcouru, en radians
uniform float sacre : hint_range(0.0, 1.0) = 0.0; // 1 : à parer
uniform float souffle : hint_range(0.0, 1.0) = 0.0; // 1 : il est parti en lambeaux
uniform float sol = -0.667;                       // la hauteur du sol, dans le repère de la sphère

varying vec3 ici;

vec3 tourner(vec3 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec3(c * p.x + s * p.z, p.y, c * p.z - s * p.x);
}

// Le bruit posé sur la sphère par trois côtés, sans couture ni pôle pincé.
vec4 nuage(vec3 p, float serre, vec2 glisse) {
	vec3 part = pow(abs(normalize(p)), vec3(4.0));
	part /= part.x + part.y + part.z;
	return texture(bruit, p.zy * serre + glisse) * part.x
		+ texture(bruit, p.xz * serre + glisse + 0.37) * part.y
		+ texture(bruit, p.xy * serre + glisse + 0.71) * part.z;
}

void vertex() {
	// La masse n'est pas une boule lisse : elle se creuse et se gonfle.
	vec3 p = tourner(VERTEX, tourne * 0.5);
	float bosse = textureLod(bruit, p.xy * 0.21 + p.z * 0.17, 2.0).r - 0.5;
	VERTEX *= 1.0 + 0.16 * bosse;
	ici = VERTEX;
}

void fragment() {
	vec4 gros = nuage(tourner(ici, tourne * 0.5), 0.20, vec2(0.0, -0.10 * tourne));
	vec4 fin = nuage(tourner(ici, -tourne * 0.8) + (gros.r - 0.5) * 0.5, 0.46, vec2(0.0, -tourne * mix(0.06, 0.45, sacre)));
	float tranche = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));   // 1 sur le tour, 0 en face
	tranche *= tranche;

	// Le voile se déchire : de grands trous, au bord effiloché.
	float etoffe = gros.r * 0.65 + fin.r * 0.35 - 0.45 * souffle;
	float plein = smoothstep(0.44, 0.60, etoffe + 0.22 * tranche);
	float bord = plein * (1.0 - smoothstep(0.60, 0.72, etoffe + 0.22 * tranche));

	// Il se fend : des lignes minces, qui s'ouvrent en grand sur l'or.
	float ligne = abs(fin.b - 0.5);
	float large = mix(0.010, 0.026, sacre) * (0.4 + 1.2 * gros.a);
	float fente = smoothstep(large, large * 0.25, ligne);
	// Un éclair la parcourt : une vague brève, jamais au même endroit.
	float vague = fract(TIME * 0.55 + gros.b * 2.6);
	float vif = exp(-vague * 9.0) + 0.55 * exp(-abs(vague - 0.13) * 60.0);
	float brule = fente * mix(0.12 + 1.6 * vif, 0.45 + 0.55 * fin.r + 0.5 * vif, sacre);
	float lueur = smoothstep(0.16, 0.0, ligne) * mix(0.35 * vif, 0.16 + 0.20 * tranche, sacre);
	vec3 braise = or * or;   // le même or, plus profond : le clair ne reste qu'au cœur des fentes

	vec3 masse = mix(noir, violet * 0.55, smoothstep(0.35, 0.75, fin.r) * (0.35 + 0.65 * tranche));
	masse = mix(masse, mix(vec3(0.10, 0.045, 0.02), braise * 0.55, smoothstep(0.35, 0.90, fin.r + 0.35 * tranche)), sacre);
	vec3 feu = mix(eclair, mix(braise, or_clair, fente * fente * fente * (0.35 + 0.65 * min(vif, 1.0))), sacre);
	float couvre = plein * mix(0.16, 0.86, tranche) + bord * 0.22;
	couvre *= mix(1.0, 0.80, sacre);
	float eclat = clamp(brule + lueur + bord * mix(0.10, 0.22, sacre) * (0.4 + tranche), 0.0, 1.6);

	ALBEDO = (masse * couvre + feu * eclat) / max(couvre + eclat, 0.001) * (1.0 + 0.6 * max(eclat - 0.7, 0.0));
	ALPHA = clamp(couvre + eclat, 0.0, 1.0) * smoothstep(sol, sol + 0.16 + 0.12 * gros.r, ici.y) * (1.0 - souffle) * (1.0 - souffle);
}
