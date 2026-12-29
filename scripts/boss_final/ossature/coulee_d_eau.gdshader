// Une coulée d'eau noire bordée d'écume : un tube le long d'un trajet, donné dans le monde.
// UV.x : autour du tube ; UV.y : 0 en tête, 1 en queue.
shader_type spatial;
render_mode cull_disabled, shadows_disabled;

const int POINTS = 16;  // comme dans coulee_d_eau.gd
uniform vec3 trajet[16];
uniform float rayon = 0.3;
uniform float reste = 1.0;  // 1 : entière ; 0 : il n'y en a plus
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 eau : source_color = vec3(0.01, 0.02, 0.03);
uniform vec3 ecume : source_color = vec3(0.85, 0.9, 0.9);

vec3 sur_le_trajet(float t) {
	float k = clamp(t, 0.0, 1.0) * float(POINTS - 1);
	int i = min(int(k), POINTS - 2);
	return mix(trajet[i], trajet[i + 1], k - float(i));
}

void vertex() {
	float t = UV.y;
	vec3 sens = normalize(sur_le_trajet(t - 0.07) - sur_le_trajet(t + 0.07) + vec3(0.0, 0.0001, 0.0));
	vec3 cote = normalize(cross(sens, abs(sens.y) > 0.95 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0)));
	float angle = UV.x * TAU;
	vec3 dehors = cote * cos(angle) + cross(cote, sens) * sin(angle);
	// Grosse derrière la tête, effilée en queue ; des renflements y courent.
	float forme = pow(sin(PI * pow(clamp(t, 0.0, 1.0) * 0.98 + 0.01, 0.6)), 0.75);
	float bosse = textureLod(bruit, vec2(UV.x * 0.5, t * 0.9 - TIME * 0.8), 4.0).b;
	VERTEX = sur_le_trajet(t) + dehors * rayon * forme * (0.6 + 0.8 * bosse) * reste;
	NORMAL = dehors;
}

void fragment() {
	// Les filets sont étirés dans le sens du courant.
	vec4 filets = texture(bruit, vec2(UV.x * 2.0, UV.y * 0.55 - TIME * 0.9));
	vec4 fin = texture(bruit, vec2(UV.x * 3.0 + 0.3, UV.y * 2.6 - TIME * 1.6));
	// La queue et ce qui s'épuise partent en lambeaux.
	if (fin.b * 0.5 + filets.b * 0.5 < smoothstep(0.5, 1.0, UV.y) * 0.6 + (1.0 - reste) * 0.5) {
		discard;
	}
	vec3 n = normalize(NORMAL);
	n = dot(n, VIEW) < 0.0 ? -n : n;
	n = normalize(n + (vec3(filets.b, fin.b, filets.a) - 0.5) * 0.35);
	float bord = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 2.5);
	float mousse = smoothstep(0.56, 0.7, fin.b * 0.65 + filets.b * 0.35);
	mousse = max(mousse, (1.0 - smoothstep(0.01, 0.05, abs(filets.b - 0.52))) * smoothstep(0.45, 0.6, fin.b) * 0.6);
	mousse = clamp(mousse * (0.5 + UV.y) + smoothstep(0.7, 1.0, UV.y) * 0.5, 0.0, 1.0);
	// Un reflet du ciel, qui ne dépend d'aucune lampe : dans le noir, on voit qu'elle est mouillée.
	float reflet = pow(max(dot(reflect(-VIEW, n), normalize(vec3(-0.35, 0.8, 0.5))), 0.0), 26.0);
	NORMAL = n;
	ALBEDO = mix(eau, ecume * 0.7, mousse);
	ROUGHNESS = mix(0.05, 0.8, mousse);
	SPECULAR = mix(0.9, 0.2, mousse);
	EMISSION = ecume * (bord * 0.2 + mousse * 0.3 + reflet * 0.6);
}
