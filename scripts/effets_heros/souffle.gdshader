// Poussière : des bouffées face à la caméra, qui gonflent puis se trouent en se dissipant.
// Éclairées par le soleil et la nuit, pour ne pas briller dans le noir.
// Mêmes instances que gerbe.gdshader ; ici, la « largeur » est la taille finale.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, specular_disabled, diffuse_lambert_wrap;

uniform sampler2D image : filter_linear_mipmap, repeat_disable;  // fumée claire sur fond noir
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float age = 0.0;
uniform float frein = 5.0;
uniform float montee = 0.35;
uniform float opacite = 0.4;
uniform vec3 couleur : source_color = vec3(0.55, 0.5, 0.42);

varying float k;
varying float alea;

void vertex() {
	float t = max(age - INSTANCE_CUSTOM.w, 0.0);
	alea = INSTANCE_CUSTOM.z;
	k = clamp(t / INSTANCE_CUSTOM.x, 0.0, 1.0);
	vec3 p = MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * (1.0 - exp(-frein * t)) / frein + vec3(0.0, montee * t, 0.0);
	float taille = INSTANCE_CUSTOM.y * mix(0.3, 1.0, sqrt(k)) * step(0.00001, t) * step(k, 0.999);
	float angle = alea * TAU + t * (fract(alea * 9.1) - 0.5) * 2.0;
	vec2 coin = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * VERTEX.xy * taille;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz + vec3(coin, 0.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + vec3(0.0, 0.0, 0.6));
}

void fragment() {
	float masse = texture(image, UV).r;
	float trous = texture(bruit, UV * 0.7 + vec2(alea * 3.1, alea * 7.7)).r;
	float seuil = k * 0.75;
	float a = smoothstep(seuil, seuil + 0.4, masse * (0.55 + 0.9 * trous));
	ALBEDO = couleur * mix(0.7, 1.15, masse);
	ALPHA = a * opacite * smoothstep(0.0, 0.05, k) * (1.0 - k);
	ROUGHNESS = 1.0;
}
