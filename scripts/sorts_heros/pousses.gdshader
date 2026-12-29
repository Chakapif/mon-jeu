// L'herbe et les petites fleurs que le soin fait lever autour de lui : elles percent, se
// déplient, puis se fanent. Une tige ou une fleur par instance, haute de 1 avant l'échelle.
// INSTANCE_CUSTOM : tirage, penche (x, z), retard (s). COLOR.r du maillage : 0 feuille,
// 0,5 cœur de la fleur, 1 pétale.
shader_type spatial;
render_mode cull_disabled, shadows_disabled, diffuse_lambert_wrap, specular_disabled;

uniform vec3 feuille : source_color = vec3(0.33, 0.44, 0.19);
uniform vec3 petale : source_color = vec3(0.90, 0.90, 0.84);
uniform vec3 coeur : source_color = vec3(0.72, 0.60, 0.25);
uniform vec3 lueur : source_color = vec3(0.70, 0.95, 0.62);
uniform float age = 0.0;
uniform float pousse_s = 0.45;
uniform float tient_s = 1.7;
uniform float fane_s = 1.1;

varying float monte;
varying float partie;
varying float fane;
varying float vif;
varying float tirage;

void vertex() {
	tirage = INSTANCE_CUSTOM.x;
	float t = age - INSTANCE_CUSTOM.w;
	float k = clamp(t / (pousse_s * mix(0.7, 1.3, tirage)), 0.0, 1.0);
	float leve = (1.0 - pow(1.0 - k, 3.0)) * (1.0 + 0.18 * sin(k * PI));
	fane = smoothstep(0.0, fane_s, t - tient_s * mix(0.7, 1.15, fract(tirage * 7.3)));
	monte = VERTEX.y;
	partie = COLOR.r;
	vif = exp(-max(t, 0.0) * 2.2);
	float a = tirage * TAU * 3.0;
	mat2 tour = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	VERTEX.xz = tour * VERTEX.xz * leve * (1.0 - 0.75 * fane);
	NORMAL.xz = tour * NORMAL.xz;
	VERTEX.y *= leve * (1.0 - 0.8 * fane) * step(0.0, t);
	vec2 vent = 0.05 * vec2(sin(TIME * 2.3 + tirage * 20.0), cos(TIME * 1.9 + tirage * 31.0));
	VERTEX.xz += (INSTANCE_CUSTOM.yz * (1.0 + 1.5 * fane) + vent) * monte * monte * leve;
	VERTEX *= 1.0 - step(0.995, fane);
	NORMAL = normalize(NORMAL + vec3(0.0, 1.2, 0.0));
}

void fragment() {
	vec3 vert = feuille * mix(0.30, 1.15, monte) * mix(0.75, 1.2, tirage);
	vec3 sec = vec3(0.36, 0.30, 0.17) * mix(0.4, 1.0, monte);
	vec3 fleur = partie > 0.75 ? petale * mix(0.75, 1.0, tirage) : coeur;
	vec3 teinte = mix(vert, fleur, step(0.25, partie));
	ALBEDO = mix(teinte, sec, 0.8 * fane);
	BACKLIGHT = ALBEDO * 0.45;
	ROUGHNESS = 1.0;
	EMISSION = lueur * vif * mix(0.05, 0.5, monte) + teinte * 0.05;
}
