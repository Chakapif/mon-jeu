// Le ciel au-dessus du désert : une coupole autour de la caméra. La poussière monte de
// l'horizon, un soleil pâle (ou la lune) la traverse, et un mur de sable barre un côté.
// Une coupole, pas un vrai ciel de Godot : celui-là recalcule ses reflets dès qu'il bouge.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D etoiles : source_color, filter_linear, repeat_enable;
uniform vec3 haut : source_color = vec3(0.2, 0.2, 0.22);
uniform vec3 horizon : source_color = vec3(0.5, 0.45, 0.38);
uniform vec3 nuage : source_color = vec3(0.3, 0.27, 0.23);
uniform vec3 mur : source_color = vec3(0.16, 0.13, 0.1);
uniform vec3 mur_clair : source_color = vec3(0.45, 0.38, 0.3);
uniform vec3 astre : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 vers_astre = vec3(0.0, 0.2, 1.0);
uniform float astre_force = 1.5;
uniform float astre_deg = 1.1;
uniform float halo = 0.6;
uniform float couvert = 0.7;        // ce que la poussière cache du ciel
uniform float force_etoiles = 0.0;
uniform vec3 vers_mur = vec3(1.0, 0.0, 0.0);
uniform float mur_haut = 0.32;
uniform float mur_large = 0.9;      // de chaque côté, en radians

varying vec3 sens;

void vertex() {
	VERTEX += (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	sens = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
}

void fragment() {
	vec3 d = normalize(sens);
	float h = max(d.y, 0.0);
	float s = max(dot(d, vers_astre), 0.0);

	vec3 ciel = mix(horizon, haut, pow(smoothstep(0.0, 0.75, h), 0.65));
	vec2 plan = d.xz / (h + 0.22);
	float n1 = texture(bruit, plan * 0.055 + vec2(TIME * 0.0016, 0.0)).r;
	float n2 = texture(bruit, plan * vec2(0.15, 0.21) + vec2(TIME * 0.0034, 0.3)).g;
	float n3 = texture(bruit, plan * 0.47 + vec2(TIME * 0.006, 0.7)).g;
	float voiles = smoothstep(0.38, 0.62, n1 * 0.45 + n2 * 0.37 + n3 * 0.18);
	float cache = clamp(voiles * couvert + (1.0 - smoothstep(0.0, 0.22, h)) * couvert, 0.0, 1.0);

	if (force_etoiles > 0.0) {
		vec2 globe = vec2(atan(d.x, d.z) / TAU + 0.5, acos(clamp(d.y, -1.0, 1.0)) / PI);
		ciel += textureLod(etoiles, globe, 0.0).rgb * force_etoiles * smoothstep(0.05, 0.4, h) * (1.0 - voiles * 0.8);
	}
	// La lumière se répand dans la poussière, et borde les voiles de son côté.
	vec3 eclaire = astre * (0.30 * pow(s, 5.0) + 0.55 * pow(s, 40.0)) * halo;
	ciel = mix(ciel, nuage + astre * pow(s, 3.0) * 0.28 * halo, voiles * couvert * smoothstep(0.02, 0.2, h));
	ciel += eclaire;
	float angle = degrees(acos(clamp(dot(d, vers_astre), -1.0, 1.0)));
	ciel += astre * astre_force * smoothstep(astre_deg, astre_deg * 0.88, angle) * mix(1.0, 0.35, voiles);

	// Le mur de sable : des bourgeons énormes, sombres dessous, éclairés du côté de l'astre.
	float az = acos(clamp(dot(normalize(d.xz), normalize(vers_mur.xz)), -1.0, 1.0));
	float cote = d.x * vers_mur.z - d.z * vers_mur.x;
	vec2 lui = vec2(sign(cote) * az, d.y);
	float dos = 1.0 - smoothstep(0.15, mur_large, az);
	float gros = texture(bruit, lui * vec2(0.26, 0.34) + vec2(TIME * 0.0018, -TIME * 0.0022)).g;
	float fins = texture(bruit, lui * vec2(0.9, 1.25) + vec2(TIME * 0.003, -TIME * 0.007)).g;
	float poils = texture(bruit, lui * vec2(3.1, 3.9) + vec2(0.0, -TIME * 0.012)).g;
	float cime = mur_haut * dos * (0.45 + 0.75 * gros + 0.28 * fins) + 0.02 * poils * dos;
	float plein = smoothstep(cime, cime - 0.05, d.y) * smoothstep(0.02, 0.2, dos);
	float volume = clamp(0.15 + 1.15 * (gros * 0.5 + fins * 0.36 + poils * 0.2 - 0.32) + 0.55 * d.y / max(cime, 0.05), 0.0, 1.0);
	vec3 sable = mix(mur, mur_clair, volume * volume * (0.55 + 0.45 * s));
	sable = mix(sable, horizon, 0.45 * (1.0 - smoothstep(0.0, 0.10, d.y)));
	ciel = mix(ciel, sable + eclaire * 0.35, plein);

	// Tout en bas, la même teinte que la brume du terrain.
	ciel = mix(ciel, horizon + eclaire * 0.6, 1.0 - smoothstep(-0.01, 0.055, d.y));
	ALBEDO = ciel * (0.985 + 0.03 * fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453));
}
