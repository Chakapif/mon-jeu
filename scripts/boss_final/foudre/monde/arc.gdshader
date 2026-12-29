// Les petits arcs du décor : une pointe de fer à l'autre, un pic à l'autre, le long des flancs.
// Une instance par arc. MODEL_MATRIX : son départ, d'où à où il va (x), par où il se courbe (y).
// INSTANCE_CUSTOM : son tirage, sa largeur (m), son rythme, sa force.
// UV.x : sa place, de 0 à 1 ; UV.y : le côté ; UV2.x : le long d'une branche ; UV2.y : laquelle.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec3 coeur : source_color = vec3(0.88, 0.91, 1.0);
uniform vec3 halo : source_color = vec3(0.42, 0.46, 0.95);

varying float force;

float hasard(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

// Une ligne brisée, qui glisse : trois tailles de cassures.
float brise(float x, float graine) {
	float somme = 0.0;
	float part = 0.55;
	for (int i = 0; i < 3; i++) {
		float c = floor(x);
		somme += (mix(hasard(c + graine), hasard(c + 1.0 + graine), fract(x)) - 0.5) * part;
		x = x * 2.7 + 11.0;
		part *= 0.55;
	}
	return somme;
}

vec3 place(float t, float s, float rang, vec3 depart, vec3 aller, vec3 courbe, vec3 travers, float g) {
	float long_ = length(aller);
	float tenu = sin(clamp(t, 0.0, 1.0) * PI);
	float glisse = TIME * 0.9;
	vec3 p = depart + aller * t + courbe * tenu;
	p += normalize(courbe) * brise(t * 5.0 + glisse, g) * long_ * 0.17 * tenu;
	p += travers * brise(t * 5.0 - glisse, g + 40.0) * long_ * 0.17 * tenu;
	if (rang > 0.5) {
		float a = hasard(g + rang * 7.0) * TAU;
		vec3 vers = normalize(aller) * 0.75 + normalize(courbe) * cos(a) * 0.7 + travers * sin(a) * 0.7;
		p += vers * s * long_ * 0.24;
		p += (normalize(courbe) * brise(s * 4.0 + glisse, g + rang) + travers * brise(s * 4.0 - glisse, g + rang * 3.0)) * long_ * 0.10 * s;
	}
	return p;
}

void vertex() {
	float cycle = TIME * INSTANCE_CUSTOM.z + INSTANCE_CUSTOM.x * 10.0;
	float f = fract(cycle) / max(INSTANCE_CUSTOM.z, 0.01);  // secondes depuis qu'il s'allume
	float vie = smoothstep(0.0, 0.08, f) * (1.0 - smoothstep(0.35, 1.0, f));
	force = vie * INSTANCE_CUSTOM.w * mix(1.0, 0.55 * (1.0 - UV2.x), step(0.5, UV2.y));
	if (vie <= 0.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);  // éteint : hors de l'écran, il ne coûte rien
	} else {
		float g = floor(cycle) * 3.7 + INSTANCE_CUSTOM.x * 100.0;
		vec3 aller = MODEL_MATRIX[0].xyz;
		vec3 courbe = MODEL_MATRIX[1].xyz;
		vec3 travers = normalize(cross(aller, courbe));
		float t = mix(UV.x, 0.15 + 0.6 * hasard(g + UV2.y), step(0.5, UV2.y));
		vec3 ici = place(t, UV2.x, UV2.y, MODEL_MATRIX[3].xyz, aller, courbe, travers, g);
		vec3 suite = UV2.y > 0.5 ? place(t, UV2.x + 0.03, UV2.y, MODEL_MATRIX[3].xyz, aller, courbe, travers, g)
			: place(t + 0.01, 0.0, 0.0, MODEL_MATRIX[3].xyz, aller, courbe, travers, g);
		vec3 oeil = CAMERA_POSITION_WORLD - ici;
		vec3 cote = normalize(cross(suite - ici, oeil) + vec3(0.00001));
		// De loin, jamais plus mince qu'un pixel et demi : sinon il scintille.
		float large = max(INSTANCE_CUSTOM.y * mix(1.0, 0.6, step(0.5, UV2.y)), length(oeil) * 0.0052);
		VERTEX = (VIEW_MATRIX * vec4(ici + cote * UV.y * large, 1.0)).xyz;
	}
}

void fragment() {
	float r = abs(UV.y);
	ALBEDO = (coeur * smoothstep(0.24, 0.06, r) + halo * pow(1.0 - r, 2.6) * 0.45) * force;
}
