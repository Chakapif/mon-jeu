// La vie qui revient au Griffon : un filet de lueur étiré le long de sa course, au bord fondu,
// qui ondule et se défait par les deux bouts. Le long de Y ; COLOR.a : le fondu de sa vie.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(0.22, 0.62, 0.30);
uniform vec3 coeur : source_color = vec3(0.66, 0.95, 0.68);
varying float graine;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 axe = MODEL_MATRIX[1].xyz;
	vec3 cote = cross(normalize(axe + vec3(1e-5)), normalize(CAMERA_POSITION_WORLD - centre));
	cote = normalize(cote + vec3(1e-5)) * length(MODEL_MATRIX[0].xyz);
	graine = fract(sin(float(INSTANCE_ID) * 12.99) * 437.6);
	VERTEX = (VIEW_MATRIX * vec4(centre + cote * VERTEX.x + axe * VERTEX.y, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float y = UV.y * 2.0 - 1.0;
	float onde = (texture(bruit, vec2(UV.y * 0.35 + graine, TIME * 0.25 + graine)).r - 0.5) * 1.1;
	float x = abs(UV.x * 2.0 - 1.0 + onde * (1.0 - y * y));
	float bouts = pow(1.0 - y * y, 1.4);
	float dechire = 0.55 + 0.75 * texture(bruit, vec2(UV.x * 0.4 + graine * 3.0, UV.y * 0.9 + TIME * 0.6)).r;
	float fil = exp(-x * x * 26.0) * bouts;
	float voile = exp(-x * x * 5.0) * (1.0 - smoothstep(0.6, 1.0, x)) * bouts * dechire;
	ALBEDO = mix(couleur, coeur, fil);
	ALPHA = clamp(fil * 0.85 + voile * 0.45, 0.0, 1.0) * COLOR.a;
}
