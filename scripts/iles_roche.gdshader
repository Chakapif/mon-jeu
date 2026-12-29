shader_type spatial;
// Les îles volantes et leurs passages de pierre (iles_decor.gd). Tout se calcule dans le repère du
// modèle : une île qui monte du lac garde sa roche. Couleur des points : r ombre des creux, g dessus
// herbeux (ou, « taillee » à 1, le ton de chaque pierre), b terre, a roche (0 : racine). UV2 : départ
// et ampleur (m) du balancement d'une pierre qui flotte.
// La face la plus en vue choisit le sens de l'image : une lecture au lieu de trois.
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roche_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D terre : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D herbe : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D herbe_relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D masques : filter_linear, repeat_disable;    // r chemin, v herbe, b terre mouillée
uniform sampler2D variation : filter_linear_mipmap, repeat_enable;
uniform vec4 reglage_roche = vec4(1.0);   // teinte, saturation
uniform vec4 reglage_taillee = vec4(1.0);
uniform vec4 reglage_terre = vec4(1.0);
uniform vec4 reglage_chemin = vec4(1.0);
uniform vec4 reglage_herbe = vec4(1.0);
uniform vec3 mousse = vec3(0.10, 0.095, 0.05);
uniform vec3 herbe_loin = vec3(0.17, 0.13, 0.08);
uniform float herbe_fin = 45.0;
uniform float taillee = 0.0;              // 1 : pierres taillées, sans dessus herbeux
uniform vec4 case_masque = vec4(0.0, 0.0, 1.0, 1.0); // coin de l'île (x, z, en mètres), et sa taille dans l'image
uniform vec2 coin_masque = vec2(0.0);
uniform float lueur = 0.0;                // part de la couleur gardée à l'ombre
varying vec3 point;
varying vec3 nl;
void vertex() {
	point = VERTEX;
	nl = NORMAL;
	VERTEX.y += sin(TIME * 0.45 + UV2.x * 6.283) * UV2.y * (1.0 - taillee);
}
vec3 regler(vec3 c, vec4 r) { float g = dot(c, vec3(0.3, 0.59, 0.11)); return max(mix(vec3(g), c, r.w), 0.0) * r.rgb; }
void fragment() {
	vec3 n = normalize(nl);
	vec3 dx = dFdx(point), dy = dFdy(point);
	vec2 taches = texture(variation, (point.xz + point.y * vec2(1.3, 0.7)) / 48.0).rg;
	vec3 col = vec3(0.0), nn = n;
	float dessus = COLOR.g * (1.0 - taillee);
	if (dessus < 0.99) {
		vec3 a = abs(n);
		vec3 u = vec3(1.0, 0.0, 0.0), v = vec3(0.0, 1.0, 0.0);
		if (a.y > max(a.x, a.z)) { v = vec3(0.0, 0.0, 1.0); }
		else if (a.x > a.z) { u = vec3(0.0, 0.0, 1.0); }
		vec2 q = vec2(dot(point, u), -dot(point, v)), qx = vec2(dot(dx, u), -dot(dx, v)), qy = vec2(dot(dy, u), -dot(dy, v));
		float e = mix(0.24, 0.5, taillee);
		vec2 place = q * e + taillee * COLOR.g * vec2(7.3, 3.9);
		vec3 ir = textureGrad(roche, place, qx * e, qy * e).rgb;
		vec3 rel = textureGrad(roche_relief, place, qx * e, qy * e).xyz * 2.0 - 1.0;
		float hr = dot(ir, vec3(0.5));
		vec3 brute = regler(ir, reglage_roche) * mix(0.62, 1.35, taches.r);
		// des bancs couchés, plus clairs ou plus sombres
		brute *= mix(0.78, 1.16, texture(variation, vec2(point.x * 0.004 + point.z * 0.003, point.y * 0.085 + taches.g * 0.05)).r);
		col = mix(brute, regler(ir, reglage_taillee) * mix(0.66, 1.3, COLOR.g) * mix(0.85, 1.15, taches.r), taillee);
		// la mousse tient sur ce qui regarde le ciel
		float m = smoothstep(0.35, 0.8, n.y + (hr - 0.25) * 0.9 + (taches.g - 0.5) * 0.7) * (1.0 - COLOR.b);
		col = mix(col, mousse * (0.55 + hr * 1.8), m * 0.55);
		if (COLOR.b > 0.02) {
			vec3 it = textureGrad(terre, q * 0.31, qx * 0.31, qy * 0.31).rgb;
			float kt = smoothstep(0.30, 0.70, COLOR.b + (dot(it, vec3(0.5)) - hr) * 0.9);
			col = mix(col, regler(it, reglage_terre) * mix(0.7, 1.3, taches.r), kt);
			rel *= 1.0 - kt * 0.5;
		}
		col = mix(vec3(0.115, 0.088, 0.062) * (0.6 + hr * 1.5), col, COLOR.a);
		nn = normalize(n + (u * rel.x + v * rel.y) * 0.85);
	}
	if (dessus > 0.01) {
		vec3 masque = texture(masques, coin_masque + (point.xz - case_masque.xy) * case_masque.zw).rgb;
		vec3 ih = texture(herbe, point.xz / 3.4).rgb;
		vec3 it = texture(terre, point.xz / 3.0).rgb;
		float hh = dot(ih, vec3(0.5)), ht = dot(it, vec3(0.5));
		vec3 sol = regler(ih, reglage_herbe) * mix(0.62, 1.38, taches.r * 0.5 + taches.g * 0.5);
		float loin = smoothstep(herbe_fin * 0.35, herbe_fin * 0.9, length(VERTEX));
		sol = mix(sol, herbe_loin * mix(0.7, 1.3, taches.r), masque.g * mix(0.35, 0.85, loin));
		float nu = smoothstep(0.30, 0.66, (1.0 - masque.g) * 0.75 + masque.b * 0.4 + (ht - hh) * 0.6);
		sol = mix(sol, regler(it, reglage_terre) * mix(0.75, 1.3, taches.r), nu);
		float use = smoothstep(0.30, 0.62, masque.r + (ht - hh) * 0.55);
		sol = mix(sol, regler(it, reglage_chemin) * mix(0.8, 1.2, taches.g), use);
		sol *= mix(1.0, 0.42, smoothstep(0.35, 0.9, masque.b));   // mouillée : plus sombre
		vec3 rel = texture(herbe_relief, point.xz / 3.4).xyz * 2.0 - 1.0;
		vec3 nd = normalize(n + vec3(rel.x, 0.0, -rel.y) * 0.8 * (1.0 - use * 0.5));
		col = mix(col, sol, dessus);
		nn = normalize(mix(nn, nd, dessus));
	}
	col *= mix(0.36, 1.0, COLOR.r);
	ALBEDO = col;
	EMISSION = col * lueur;
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * nn, 0.0)).xyz);
}
