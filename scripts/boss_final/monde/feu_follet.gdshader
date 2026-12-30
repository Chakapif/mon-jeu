shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// La force d'un esprit qui s'élève d'un autel : une flamme lente, sans fumée, tournée vers
// la caméra. Le cœur est presque blanc, le bord prend la couleur de l'élément.

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec4 couleur : source_color = vec4(0.6, 0.9, 1.0, 1.0);
uniform float eclat = 1.6;

void vertex() {
	// Debout, tournée vers la caméra autour de la verticale seulement.
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 vers = normalize((INV_VIEW_MATRIX[3].xyz - centre) * vec3(1.0, 0.0, 1.0) + vec3(0.0001, 0.0, 0.0));
	vec3 cote = vec3(vers.z, 0.0, -vers.x);
	vec3 ici = centre + (cote * VERTEX.x + vec3(0.0, VERTEX.y, 0.0)) * length(MODEL_MATRIX[1].xyz);
	VERTEX = (VIEW_MATRIX * vec4(ici, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * 2.0, 1.0 - UV.y);
	float a = texture(bruit, vec2(p.x * 0.22, p.y * 0.35 - TIME * 0.32)).r - 0.5;
	float b = texture(bruit, vec2(p.x * 0.6 + 0.3, p.y * 0.8 - TIME * 0.62)).r - 0.5;
	p.x += (a * 1.5 + b * 0.6) * p.y;
	float large = 0.62 * smoothstep(-0.02, 0.16, p.y) * pow(max(1.0 - p.y, 0.0), 0.75);
	float d = abs(p.x) / max(large, 0.001) + max(b, 0.0) * p.y * 2.2;
	float corps = smoothstep(1.0, 0.25, d);
	float coeur = smoothstep(0.55, 0.0, d) * smoothstep(0.75, 0.05, p.y);
	ALBEDO = mix(couleur.rgb, vec3(1.0), coeur * 0.75) * eclat * mix(0.7, 1.3, coeur);
	ALPHA = clamp(corps * (0.35 + 0.65 * coeur + b) * smoothstep(1.0, 0.55, p.y), 0.0, 1.0) * couleur.a;
}
