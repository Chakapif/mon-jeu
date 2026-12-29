shader_type sky;
// Nuit polaire : aurore en rideaux, étoiles, lune voilée. Aucune image à charger
// sauf un bruit. Les couleurs viennent de l'ambiance du monde.
// Tout se dessine d'un coup : en Compatibilité, Godot ne calcule pas la passe à
// demi-résolution (use_half_res_pass), et l'aurore y disparaissait.
uniform sampler2D bruit : hint_default_white, filter_linear, repeat_enable;
uniform vec3 zenith : source_color = vec3(0.010, 0.022, 0.050);
uniform vec3 horizon : source_color = vec3(0.075, 0.125, 0.190);
uniform vec3 aurore_bas : source_color = vec3(0.10, 0.95, 0.55);
uniform vec3 aurore_haut : source_color = vec3(0.16, 0.30, 0.75);
uniform float aurore = 1.0;
uniform vec3 lune_vers = vec3(0.55, 0.42, -0.72);
uniform vec3 lune_couleur : source_color = vec3(0.82, 0.90, 1.0);
uniform float vitesse = 1.0;

float hasard(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

// Le rideau : on traverse une couche haute, du bas vers le haut.
vec3 rideaux(vec3 d, float temps) {
	vec3 a = vec3(0.0);
	// Un décalage par point : sans lui, les tranches se voient et se répètent.
	float grain = hasard(floor(d.xz / (d.y + 0.12) * 260.0));
	for (int i = 0; i < 22; i++) {
		float t = (float(i) + grain) / 22.0;
		vec2 q = d.xz / (d.y + 0.12) * (1.0 + t * 0.42);
		float plis = textureLod(bruit, q * 0.055 + vec2(temps * 0.0022, 0.0), 0.0).r;
		float bande = 1.0 - abs(plis - 0.5) * 8.0;
		if (bande <= 0.0) {
			continue;
		}
		float raies = textureLod(bruit, vec2(q.x * 0.9 + plis * 2.0, q.y * 0.9 - temps * 0.006), 0.0).r;
		a += mix(aurore_bas, aurore_haut, smoothstep(0.05, 0.75, t)) * bande * smoothstep(0.30, 0.75, raies) * exp(-t * 2.6);
	}
	return a * smoothstep(0.03, 0.22, d.y) * 0.25;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = max(d.y, 0.0);
	vec3 c = mix(horizon, zenith, pow(h, 0.45));
	float m = dot(d, normalize(lune_vers));
	c += lune_couleur * (pow(max(m, 0.0), 350.0) * 0.30 + pow(max(m, 0.0), 24.0) * 0.05);
	if (!AT_CUBEMAP_PASS) {  // trop fin pour un reflet
		vec2 g = d.xz / (d.y + 0.35) * 300.0;
		vec2 k = floor(g);
		float point = smoothstep(0.62, 0.0, length(fract(g) - 0.5 - (vec2(hasard(k + 3.1), hasard(k + 7.7)) - 0.5) * 0.5));
		float etoile = step(0.992, hasard(k)) * point * smoothstep(0.05, 0.4, d.y) * (0.12 + 1.3 * pow(hasard(k + 1.3), 5.0));
		float disque = smoothstep(0.99935, 0.99955, m) * (0.75 + 0.45 * texture(bruit, d.xy * 9.0).r) * 2.2;
		c += etoile * vec3(0.8, 0.9, 1.0) + lune_couleur * disque;
	}
	float voile = textureLod(bruit, d.xz / (d.y + 0.3) * 0.25 + TIME * 0.0007 * vitesse, 0.0).r;
	c = mix(c, horizon * 0.9, smoothstep(0.45, 0.80, voile) * 0.55 * smoothstep(0.75, 0.0, h));
	if (d.y > 0.03 && aurore > 0.0) {
		c += rideaux(d, TIME * vitesse) * aurore;
	}
	COLOR = c;
}
