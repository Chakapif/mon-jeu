// Le sable que le vent emporte : en nappes au ras du sol, ou arraché aux crêtes des dunes.
// « crete » : la bande est déjà en place (dunes.glb). Sinon, une instance par nappe, qui file
// avec le vent et se tourne vers la caméra. INSTANCE_CUSTOM : quatre tirages.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(0.66, 0.6, 0.5);
uniform float opacite = 0.3;
uniform bool crete = false;
uniform vec2 vent = vec2(1.0, 0.0);  // vers où il va, dans le repère du nœud
uniform float allure = 9.0;
uniform float champ_m = 70.0;        // les nappes tournent en rond dans ce carré
uniform float pres_m = 6.0;          // plus près de la caméra, plus rien
uniform float loin_m = 16.0;         // entière à partir de là

varying float force;
varying vec2 lu;
varying float sort;

void vertex() {
	if (crete) {
		lu = vec2(UV.x * 2.4, UV.y);
		force = COLOR.r;
		sort = 0.0;
	} else {
		vec4 t = INSTANCE_CUSTOM;
		vec2 travers = vec2(-vent.y, vent.x);
		float va = fract(t.x + TIME * allure * (0.75 + 0.5 * t.z) / champ_m);
		vec2 ici = vent * (va - 0.5) * champ_m + travers * (t.y - 0.5) * champ_m;
		vec3 centre = (MODEL_MATRIX * vec4(ici.x, 0.0, ici.y, 1.0)).xyz;
		vec3 droite = INV_VIEW_MATRIX[0].xyz;
		droite = normalize(vec3(droite.x, 0.0, droite.z) + vec3(0.0001));
		float large = mix(5.0, 11.0, t.w);
		float haut = mix(0.7, 2.0, t.z);
		vec3 monde = centre + droite * (UV.x - 0.5) * large + vec3(0.0, (1.0 - UV.y) * haut - 0.08, 0.0);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(monde, 1.0)).xyz;
		lu = vec2(UV.x * large * 0.12, 1.0 - UV.y);
		// Il naît et meurt au bord du champ, et s'éteint aux deux bouts.
		force = smoothstep(0.0, 0.15, va) * smoothstep(1.0, 0.85, va);
		sort = t.x * 7.0 + t.y;
	}
}

void fragment() {
	float d = length(VERTEX);
	float s = dot(normalize((MODEL_MATRIX * vec4(vent.x, 0.0, vent.y, 0.0)).xyz), INV_VIEW_MATRIX[0].xyz);
	float sens = crete ? 1.0 : sign(s + 0.001);
	float a = texture(bruit, vec2(lu.x - sens * TIME * 0.32 + sort, lu.y * 0.30 + TIME * (crete ? -0.5 : 0.04))).r;
	float b = texture(bruit, vec2(lu.x * 2.7 - sens * TIME * 0.75 + sort, lu.y * 0.8 + sort - TIME * (crete ? 0.9 : 0.0))).g;
	float bouts = crete ? 1.0 : smoothstep(0.0, 0.3, UV.x) * smoothstep(1.0, 0.7, UV.x);
	float haut = pow(clamp(1.0 - lu.y, 0.0, 1.0), crete ? 1.2 : 1.6) * smoothstep(0.0, 0.06, lu.y + (crete ? 0.06 : 0.0));
	float corps = smoothstep(0.38, 0.80, a * 0.6 + b * 0.4 + (haut - 0.5) * 0.35);
	ALBEDO = teinte;
	ALPHA = corps * haut * bouts * force * opacite * smoothstep(pres_m, loin_m, d);
}
