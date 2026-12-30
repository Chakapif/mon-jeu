// Les dalles qu'un choc dresse (choc.gd) : elles jaillissent du sol l'une après l'autre,
// restent plantées de travers, puis s'enfoncent. Une par instance, déjà penchée et à sa place.
// INSTANCE_CUSTOM : retard (part de l'onde), tirage, de combien elle sort en mètres, taille.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx, shadows_disabled, fog_disabled, world_vertex_coords;
#include "annonces/limite.gdshaderinc"
#include "roche_vue.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 pierre : source_color = vec3(0.3, 0.29, 0.36);    // le dessus : le sol, tel qu'il était
uniform vec3 cassure : source_color = vec3(0.09, 0.08, 0.07);  // la tranche
uniform vec3 magie : source_color = vec3(0.0);                 // ce qui luit dessous, un instant
uniform float onde_s = 0.14;
uniform float tient_s = 1.2;
uniform float defait_s = 0.8;
uniform float age = -1.0;

varying vec2 grain;
varying float face;
varying float au_jour;
varying float monte;   // mètres au-dessus de son pied
varying float ardeur;

void vertex() {
	float a = INSTANCE_CUSTOM.y;
	vec3 pied = MODEL_MATRIX[3].xyz;
	float t = age - INSTANCE_CUSTOM.x * onde_s - a * 0.05;
	float k = clamp(t / 0.1, 0.0, 1.0) - 1.0;
	float sortie = t < 0.0 ? 0.0 : 1.0 + 1.9 * k * k * k + 0.9 * k * k;  // un peu trop haut, puis en place
	float part_s = tient_s * mix(0.75, 1.15, fract(a * 7.31));
	float coule = smoothstep(0.0, 1.0, (t - part_s) / defait_s);
	vec3 ici = VERTEX - pied;
	grain = grain_de_roche(ici, NORMAL) * 0.8 + vec2(a, fract(a * 29.3)) * 7.0;
	au_jour = smoothstep(0.75, 0.9, normalize(transpose(mat3(MODEL_MATRIX)) * NORMAL).y);
	face = CUSTOM0.w;
	VERTEX.y += (sortie - 1.0 - 1.1 * coule) * (INSTANCE_CUSTOM.z + INSTANCE_CUSTOM.w);
	// Elle tremble avant de couler, et s'efface contre la caméra.
	VERTEX.xz += vec2(sin(TIME * 47.0 + a * 40.0), sin(TIME * 53.0 + a * 90.0)) * 0.012 * smoothstep(-0.25, 0.0, t - part_s);
	float gros = step(0.0, t) * (1.0 - step(0.999, coule)) * dans_la_limite(pied) * smoothstep(1.2, 2.6, distance(CAMERA_POSITION_WORLD, pied));
	VERTEX = mix(pied, VERTEX, gros);
	monte = VERTEX.y - pied.y + INSTANCE_CUSTOM.z;
	ardeur = clamp(0.5 - 0.7 * NORMAL.y, 0.0, 1.0) * exp(-max(t, 0.0) * 1.8);
}

void fragment() {
	float clarte;
	float rugueux;
	roche_vue(bruit, grain, face, VERTEX, NORMAL, clarte, rugueux);
	// Son pied est dans l'ombre du trou d'où elle sort : elle est plantée, pas posée.
	ALBEDO = mix(cassure, pierre, 0.8 * au_jour) * clarte * mix(0.25, 1.0, smoothstep(-0.05, 0.3, monte));
	ROUGHNESS = rugueux;
	SPECULAR = 0.25;
	EMISSION = magie * ardeur * ardeur * (0.4 + 0.6 * clarte) * 0.9;
}
