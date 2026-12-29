// La forme du héros, en givre, laissée d'où il s'est téléporté : le vent de son départ la
// mange de haut en bas et l'emporte vers où il est parti.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx, shadows_disabled, skip_vertex_transform;

uniform sampler2D nuages : filter_linear_mipmap, repeat_enable;
uniform vec3 givre : source_color = vec3(0.70, 0.78, 0.83);
uniform vec3 glace : source_color = vec3(0.24, 0.35, 0.44);
uniform vec3 vers = vec3(0.0, 0.0, 1.0);  // où il est parti, dans le monde
uniform vec3 pied = vec3(0.0);
uniform float haut = 2.0;
uniform float age = 0.0;
uniform float tient_s = 0.12;
uniform float mange_s = 0.75;

varying vec3 ou;
varying float seuil;

void vertex() {
	vec3 ici = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 la = ici - pied;
	float k = max(age - tient_s, 0.0) / mange_s;
	float n = textureLod(nuages, la.xy * 0.45 + la.z * 0.3, 0.0).r;
	// D'abord la tête et le dos, face au vent ; les pieds en dernier.
	seuil = k * 1.9 - 0.75 * (1.0 - clamp(la.y / haut, 0.0, 1.0)) - 0.25 * clamp(dot(la, vers) + 0.5, 0.0, 1.0);
	float part = smoothstep(0.05, 0.9, seuil);
	ici += (vers * (0.5 + 1.6 * n) + vec3(0.0, 0.25 * n, 0.0)) * part * part;
	ou = la;
	VERTEX = (VIEW_MATRIX * vec4(ici, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	float gros = texture(nuages, ou.xy * 0.62 + ou.z * 0.41).r;
	float fin = texture(nuages, ou.zy * 2.3 + ou.x * 1.1).r;
	float tenue = gros * 0.6 + fin * 0.4;
	float reste = tenue - seuil;
	if (reste < 0.0) {
		discard;
	}
	float arete = 1.0 - smoothstep(0.0, 0.10, reste);
	float bord = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	NORMAL = normalize(NORMAL + vec3(fin - 0.5, gros - 0.5, 0.0) * 1.1);
	ALBEDO = mix(glace, givre, clamp(smoothstep(0.35, 0.62, fin) + 0.6 * bord, 0.0, 1.0));
	ROUGHNESS = 0.45;
	SPECULAR = 0.5;
	EMISSION = givre * (0.10 * bord + 0.55 * arete);
}
