shader_type spatial;
// Herbe : un tapis de touffes qui suit la vue. La place, la hauteur du sol et l'absence d'herbe
// (chemins, château, eau) se lisent dans deux images ; rien n'est stocké par touffe.
// Les marques (sol_lande.gd) la couchent sous une annonce d'attaque, ou la brûlent.
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, shadows_disabled;
uniform sampler2D image : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D hauteurs : filter_linear, repeat_disable;
uniform sampler2D masque : filter_linear, repeat_disable;
uniform vec4 zone = vec4(-250.0, -250.0, 500.0, 500.0); // ce que couvre le masque : x, z, largeur, longueur (m)
// Une carte décrite par des données (scripts/monde) a une autre image à la place du masque :
// r terre et chemins, v roche, b bois et fourrés, a neige ou cendre.
uniform bool monde_de_donnees = false;
uniform sampler2D teintes : filter_linear, repeat_disable; // la couleur de chaque région, 0,5 = neutre
uniform float force_teintes = 0.0;
uniform float niveau_eau = -0.6;
uniform vec4 zone_relief = vec4(-251.25, -251.25, 502.5, 502.5); // de même pour les hauteurs, lue dans le relief
uniform vec3 oeil;
uniform float cote = 56.0;      // côté du tapis (m)
uniform float taille = 0.95;
uniform vec3 teinte = vec3(1.0);
uniform vec3 teinte_sol = vec3(0.1);
uniform float lumiere = 1.0;
uniform float lueur = 0.0;      // part de la couleur gardée à l'ombre
const int MARQUES = 16;
uniform vec4 marques[MARQUES];  // x, z, rayon (m), force : 1 couchée, -1 brûlée, 0 rien
uniform int nombre_marques = 0;
varying float brulee;
varying float pied;
varying float presence;
float alea(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	vec2 base = MODEL_MATRIX[3].xz;
	vec2 case_ = floor((oeil.xz - base) / cote + 0.5);
	vec2 p = base + case_ * cote;
	vec2 cle = floor(p * 4.0);
	float a = alea(cle), b = alea(cle + 7.3), c = alea(cle + 3.1), e = alea(cle + 5.7);
	float h = textureLod(hauteurs, (p - zone_relief.xy) / zone_relief.zw, 0.0).r;
	vec4 m = textureLod(masque, (p - zone.xy) / zone.zw, 0.0);
	COLOR.rgb = vec3(1.0);
	if (monde_de_donnees) { // ni dans l'eau, ni sur la roche, ni dans une pente raide
		float hx = textureLod(hauteurs, (p + vec2(2.0, 0.0) - zone_relief.xy) / zone_relief.zw, 0.0).r;
		float hz = textureLod(hauteurs, (p + vec2(0.0, 2.0) - zone_relief.xy) / zone_relief.zw, 0.0).r;
		float permis = step(niveau_eau + 0.25, h) * (1.0 - smoothstep(0.35, 0.6, length(vec2(hx - h, hz - h)) * 0.5));
		m = vec4(m.r, (1.0 - m.r) * (1.0 - m.g) * (1.0 - m.a) * permis, 0.0, 1.0 - m.b);
		COLOR.rgb = mix(vec3(1.0), textureLod(teintes, (p - zone.xy) / zone.zw, 0.0).rgb * 2.0, force_teintes);
	}
	float loin = length(p - oeil.xz);
	float fin = 1.0 - smoothstep(cote * 0.34, cote * 0.49, loin);
	presence = step(0.02 + c * 0.72, m.g) * fin;
	float ech = taille * mix(0.7, 1.35, a) * presence;
	float an = b * 6.283;
	mat2 r = mat2(vec2(cos(an), sin(an)), vec2(-sin(an), cos(an)));
	float couchee = 0.0;
	brulee = 0.0;
	for (int i = 0; i < nombre_marques; i++) {
		float dedans = 1.0 - smoothstep(marques[i].z + 0.3, marques[i].z + 0.8, distance(p, marques[i].xy));
		couchee = max(couchee, dedans * marques[i].w);
		brulee = max(brulee, dedans * -marques[i].w);
	}
	vec3 v = VERTEX * vec3(1.0, 1.0 - 0.9 * couchee - 0.6 * brulee, 1.0);
	v.xz = r * v.xz;
	v *= ech;
	pied = UV.y;
	float vague = sin(TIME * 1.3 + p.x * 0.35 + p.y * 0.21) * 0.5 + sin(TIME * 2.7 + p.x) * 0.2;
	v.xz += vec2(0.10, 0.06) * vague * (1.0 - UV.y) * ech;
	vec3 w = vec3(p.x, h - 0.02 - 0.085 * ech, p.y) + v;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * normalize(vec3(v.x * 0.5, 1.0, v.z * 0.5)));
	UV.x = (floor(e * 3.999) + UV.x) * 0.25;
	COLOR.rgb *= mix(0.75, 1.2, m.a) * mix(0.85, 1.15, b);
}
void fragment() {
	vec4 c = texture(image, UV);
	if (c.a < 0.36) { discard; }
	ALBEDO = mix(min(c.rgb * teinte * COLOR.rgb * lumiere, vec3(0.42, 0.33, 0.21)), teinte_sol * COLOR.r, smoothstep(0.35, 0.9, pied) * 0.9) * (1.0 - 0.9 * brulee);
	EMISSION = ALBEDO * lueur;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	BACKLIGHT = c.rgb * teinte * 0.35 * (1.0 - pied);
	ROUGHNESS = 1.0;
}
