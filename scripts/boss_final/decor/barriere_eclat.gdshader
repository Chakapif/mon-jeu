shader_type spatial;
render_mode shadows_disabled;
// Les éclats de roche qui tournent autour du Sorcier, comme les restes d'une coquille. La même
// roche noire que sous la dalle. Leurs veines sont violettes, puis d'or quand il faut parer.
// INSTANCE_CUSTOM : sa place sur le tour, sa hauteur, sa vitesse, et son hasard.

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roche_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 couleur_roche : source_color = vec3(0.23, 0.22, 0.24);
uniform vec3 eclair : source_color = vec3(0.70, 0.42, 1.0);
uniform vec3 or : source_color = vec3(0.95, 0.81, 0.56);
uniform float tourne = 0.0;
uniform float sacre : hint_range(0.0, 1.0) = 0.0;
uniform float souffle : hint_range(0.0, 1.0) = 0.0;   // projetés au ras du sol
uniform float portee = 10.0;                          // jusqu'où, dans le repère de la coquille

varying vec3 ici;
varying vec3 normale_ici;
varying flat float hasard;

mat3 autour(vec3 axe, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	vec3 a = axe * (1.0 - c);
	return mat3(vec3(a.x * axe.x + c, a.x * axe.y + s * axe.z, a.x * axe.z - s * axe.y),
		vec3(a.y * axe.x - s * axe.z, a.y * axe.y + c, a.y * axe.z + s * axe.x),
		vec3(a.z * axe.x + s * axe.y, a.z * axe.y - s * axe.x, a.z * axe.z + c));
}

void vertex() {
	hasard = INSTANCE_CUSTOM.w;
	float autre = fract(hasard * 17.31);
	float tour = INSTANCE_CUSTOM.x + tourne * INSTANCE_CUSTOM.z;
	float haut = INSTANCE_CUSTOM.y + 0.035 * sin(tourne * 1.7 + hasard * 6.28);
	float large = sqrt(max(1.0 - haut * haut, 0.0));
	vec3 dehors = vec3(cos(tour) * large, haut, sin(tour) * large);
	vec3 cote = vec3(-sin(tour), 0.0, cos(tour));
	// Posé à plat sur la coquille, puis penché ; projeté, il culbute.
	mat3 pose = mat3(cote, cross(dehors, cote), dehors);
	pose = pose * autour(vec3(0.0, 0.0, 1.0), hasard * 6.28) * autour(vec3(1.0, 0.0, 0.0), (autre - 0.5) * 1.3 + 0.25 * sin(tourne + autre * 6.28) + souffle * (4.0 + 6.0 * autre));
	ici = VERTEX;
	normale_ici = NORMAL;
	float loin = 1.0 + 0.10 * (autre - 0.3) + souffle * (portee - 1.0) * mix(0.55, 1.0, hasard);
	// Projetés, ils filent à plat : ceux du haut redescendent, et tous rasent la dalle.
	vec3 a_plat = vec3(cos(tour), 0.0, sin(tour)) * loin + vec3(0.0, mix(haut, -0.45 + 0.5 * autre * autre, souffle) + 0.9 * souffle * (1.0 - souffle) * autre, 0.0);
	vec3 place = mix(dehors * loin, a_plat, smoothstep(0.0, 0.12, souffle));
	place += sacre * (1.0 - souffle) * 0.012 * vec3(sin(TIME * 47.0 + hasard * 90.0), sin(TIME * 53.0 + autre * 70.0), cos(TIME * 43.0 + hasard * 50.0));
	VERTEX = place + pose * VERTEX * mix(0.45, 1.5, autre * autre) * (1.0 - smoothstep(0.80, 1.0, souffle));
	NORMAL = pose * NORMAL;
}

void fragment() {
	vec3 cote = abs(normale_ici);
	vec3 p = ici * 3.2 + hasard * 7.0;
	vec2 uv = cote.y > max(cote.x, cote.z) ? p.xz : (cote.x > cote.z ? p.zy : p.xy);
	vec3 bosse = texture(roche_relief, uv).rgb * 2.0 - 1.0;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bosse.xy, 0.0, 0.0)).xyz * 0.6);
	ALBEDO = couleur_roche * clamp(2.8 * dot(texture(roche, uv).rgb, vec3(1.0)) - 0.15, 0.25, 1.4);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	float veine = abs(texture(bruit, uv * 0.22).b - 0.5);
	float large = mix(0.012, 0.035, sacre);
	float fente = smoothstep(large, large * 0.3, veine);
	float bat = 0.55 + 0.45 * sin(TIME * mix(1.6, 14.0, sacre) + hasard * 30.0);
	ALBEDO *= 1.0 - 0.7 * fente;
	// La lumière du voile, derrière eux, mord leur contour.
	float tranche = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);
	EMISSION = mix(eclair, or * or * 1.5, sacre) * (fente * (0.35 + 0.65 * bat) + tranche * mix(0.10, 0.45, sacre) + smoothstep(large * 5.0, 0.0, veine) * 0.18 * sacre);
}
