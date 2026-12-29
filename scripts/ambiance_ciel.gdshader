shader_type sky;
// Ciel spatial (scripts/ambiance.gd) : la vraie Voie lactée, des étoiles, une nébuleuse et
// trois astres éclairés par le soleil de la scène. Tout est à l'infini : rien ne
// bouge quand le joueur se déplace. Pas de TIME ici : Godot recalculerait le
// ciel sans arrêt.

uniform sampler2D etoiles : source_color, filter_linear, repeat_enable;
uniform sampler2D nebuleuse : filter_linear, repeat_enable;
uniform sampler2D geante : source_color, filter_linear, repeat_enable;
uniform sampler2D lune : source_color, filter_linear, repeat_enable;
uniform mat3 rotation_etoiles;
uniform float force_etoiles = 1.0;
uniform bool etoiles_rondes = false; // vrai : « etoiles » est la Voie lactée seule, et le ciel dessine les étoiles
uniform vec3 fond : source_color = vec3(0.0);
uniform bool reflets = false; // vrai : le métal reflète le dégradé des trois couleurs qui suivent
uniform vec3 reflet_haut = vec3(0.0);
uniform vec3 reflet_horizon = vec3(0.0);
uniform vec3 reflet_bas = vec3(0.0);
uniform vec3 couleur_a : source_color = vec3(0.5, 0.25, 0.65);
uniform vec3 couleur_b : source_color = vec3(0.2, 0.35, 0.6);
uniform vec3 couleur_c : source_color = vec3(0.6, 0.3, 0.45);
uniform float force_nebuleuse = 1.0;
uniform vec3 couleur_soleil : source_color = vec3(1.0);
// Direction du soleil, vue de la carte (le ciel n'a pas toujours de lumière).
uniform vec3 vers_soleil = vec3(0.0, 1.0, 0.0);

// Astre 0 : la géante aux anneaux. 1 et 2 : les lunes.
uniform vec4 astres[3];      // direction, rayon apparent (sinus)
uniform vec3 teintes[3];
uniform vec3 axe_anneau = vec3(0.0, 1.0, 0.0);
uniform vec2 anneau = vec2(1.3, 2.2);  // bords, en rayons de la géante
uniform vec3 couleur_anneau : source_color = vec3(0.8, 0.75, 0.7);

vec2 carte(vec3 d) {
	return vec2(atan(d.x, -d.z) / TAU + 0.5, acos(clamp(d.y, -1.0, 1.0)) / PI);
}

vec3 hasard(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// Un semis d'étoiles : au plus une par case d'un cube posé autour du joueur, loin des bords
// de sa case. Un point d'image agrandi donnait un carré ; ici, l'étoile est un petit rond
// jamais plus fin que l'écran ne peut le dessiner : elle ne papillote pas quand on tourne.
vec3 semis(vec3 d, float cases, float part, float force, float pixel) {
	vec3 a = abs(d);
	float grand = max(a.x, max(a.y, a.z));
	vec3 face = step(vec3(grand), a) * sign(d);
	vec2 q = a.x == grand ? d.yz : (a.y == grand ? d.xz : d.xy);
	vec2 place = floor((q / grand * 0.5 + 0.5) * cases);
	vec3 graine = vec3(place, dot(face, vec3(17.0, 43.0, 71.0)) + cases);
	vec3 h = hasard(graine);
	if (h.z > part) {
		return vec3(0.0);
	}
	vec2 o = (place + 0.25 + 0.5 * h.xy) / cases * 2.0 - 1.0;
	vec3 centre = normalize(a.x == grand ? vec3(face.x, o) : (a.y == grand ? vec3(o.x, face.y, o.y) : vec3(o, face.z)));
	vec3 k = hasard(graine + 91.7);
	// Beaucoup de faibles, très peu de vives.
	float eclat = 0.10 + 0.90 * k.x * k.x * k.x * k.x * k.x;
	float rayon = max(pixel * (0.62 + 0.38 * eclat), 0.0005);
	float ecart = distance(d, centre) / rayon;
	vec3 teinte = k.y < 0.5 ? mix(vec3(0.68, 0.80, 1.0), vec3(1.0), k.y * 2.0)
			: mix(vec3(1.0), vec3(1.0, 0.80, 0.58), (k.y - 0.5) * 2.0);
	return teinte * (eclat * force * exp(-0.5 * ecart * ecart));
}

// Lumière du soleil sur l'anneau : l'ombre de la planète y tombe.
float ombre_sur_anneau(vec3 p) {
	float le_long = dot(p, vers_soleil);
	float ecart = length(p - vers_soleil * le_long);
	return le_long > 0.0 ? 1.0 : smoothstep(0.94, 1.04, ecart);
}

void sky() {
	if (AT_CUBEMAP_PASS) {
		// Le reflet, calculé une seule fois : ciel sombre, horizon clair, sol sombre. Pas les
		// étoiles, trop sombres pour éclairer un métal. Sans « reflets », personne ne le lit.
		COLOR = !reflets ? fond : EYEDIR.y > 0.0 ? mix(reflet_horizon, reflet_haut, pow(EYEDIR.y, 0.45))
				: mix(reflet_horizon, reflet_bas, pow(-EYEDIR.y, 0.35));
	} else {
		vec3 d = EYEDIR;
		vec2 uv = carte(rotation_etoiles * d);
		vec3 voie = textureLod(etoiles, uv, 0.0).rgb;
		if (etoiles_rondes) {
			// La taille d'un point de l'écran, en angle. La Voie lactée en porte davantage.
			float pixel = max(length(dFdx(d)), length(dFdy(d)));
			float foule = clamp(0.35 + dot(voie, vec3(1.1)), 0.0, 1.0);
			voie += semis(d, 30.0, 0.22, 1.1, pixel) + semis(d, 64.0, 0.55 * foule, 0.55, pixel)
					+ semis(d, 118.0, 0.8 * foule, 0.28, pixel);
		}
		vec3 ciel = fond + voie * force_etoiles;
		vec3 n = textureLod(nebuleuse, uv, 0.0).rgb;
		n *= n * force_nebuleuse;
		ciel += n.r * couleur_a + n.g * couleur_b + n.b * couleur_c;

		// Le soleil : un disque net et son éclat.
		float s = max(dot(d, vers_soleil), 0.0);
		vec3 eclat = couleur_soleil * (smoothstep(0.99985, 0.99992, s) * 4.0
				+ pow(s, 2500.0) * 0.9 + pow(s, 180.0) * 0.16);

		for (int i = 0; i < 3; i++) {
			vec3 centre = astres[i].xyz;
			float r = astres[i].w;
			float portee = i == 0 ? r * anneau.y * 1.02 : r * 1.05;
			float vers = dot(d, centre);
			if (vers <= 0.0 || 1.0 - vers * vers > portee * portee) {
				continue;
			}
			// En rayons de l'astre, son centre à l'origine.
			float b = vers;
			float ecart2 = 1.0 - vers * vers;
			float bord = r - sqrt(max(ecart2, 0.0));
			float finesse = max(fwidth(vers) * 1.2, 0.0012);
			float plein = smoothstep(-finesse, finesse, bord);
			float t = b - sqrt(max(r * r - ecart2, 0.0));
			if (bord > -finesse) {
				vec3 normale = normalize(d * t - centre);
				float jour = dot(normale, vers_soleil);
				float lumiere = smoothstep(-0.12, 0.35, jour) * (0.35 + 0.65 * max(jour, 0.0));
				vec3 sol;
				if (i == 0) {
					// Bandes : la carte est posée autour de l'axe de l'anneau.
					vec3 u = normalize(cross(axe_anneau, vec3(0.0, 0.0, 1.0)));
					vec3 v = cross(axe_anneau, u);
					sol = textureLod(geante, carte(vec3(dot(normale, u), dot(normale, axe_anneau),
							dot(normale, v))), 0.0).rgb;
				} else {
					sol = textureLod(lune, carte(normale), 0.0).rgb;
				}
				sol *= teintes[i] * (lumiere + 0.015);
				// Un liseré d'air, du côté du jour.
				float rase = 1.0 + dot(normale, d);
				sol += teintes[i] * couleur_b * pow(clamp(rase, 0.0, 1.0), 3.0) * lumiere * (i == 0 ? 0.9 : 0.15);
				ciel = mix(ciel, sol, plein);
			}
			if (i == 0) {
				float pente = dot(d, axe_anneau);
				float ta = dot(centre, axe_anneau) / (abs(pente) < 0.0001 ? 0.0001 : pente);
				vec3 p = (d * ta - centre) / r;
				float q = (length(p) - anneau.x) / (anneau.y - anneau.x);
				// Devant la planète ou à côté, jamais derrière elle.
				if (ta > 0.0 && q > 0.0 && q < 1.0 && (plein < 0.5 || ta < t)) {
					float stries = 0.55 + 0.25 * sin(q * 41.0) + 0.12 * sin(q * 97.0 + 1.3) + 0.08 * sin(q * 223.0);
					float vide = smoothstep(0.0, 0.02, abs(q - 0.62) - 0.025);
					float densite = stries * vide * smoothstep(0.0, 0.06, q) * (1.0 - smoothstep(0.9, 1.0, q));
					ciel = mix(ciel, couleur_anneau * (0.05 + 0.95 * ombre_sur_anneau(p)), clamp(densite, 0.0, 1.0) * 0.85);
				}
				eclat *= 1.0 - plein;
			}
		}
		// Un grain d'un demi-niveau : pas d'escaliers dans les noirs.
		float grain = fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584)))) - 0.5;
		COLOR = max(ciel + eclat + grain * 0.0015, vec3(0.0));
	}
}
