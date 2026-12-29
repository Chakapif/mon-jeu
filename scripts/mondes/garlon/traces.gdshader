shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled, shadows_disabled;
// Les empreintes dans la neige (traces.gd) : un bourrelet de vraie neige autour d'un creux. Elles se
// referment en s'aplatissant. Donnée de chacune : quand, combien de temps, profondeur, sang.
uniform sampler2D neige : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 teinte = vec4(0.8, 0.84, 0.92, 0.5);
uniform vec3 creux_teinte : source_color = vec3(0.20, 0.27, 0.38);
uniform vec3 sang_teinte : source_color = vec3(0.30, 0.012, 0.010);
uniform float maintenant = 0.0;
uniform float tour_s = 256.0;
varying vec3 p;
varying float fond;
varying float reste;
varying float sang;

void vertex() {
	float age = mod(maintenant - INSTANCE_CUSTOM.x + tour_s, tour_s);
	reste = INSTANCE_CUSTOM.y <= 0.0 ? 0.0 : 1.0 - smoothstep(INSTANCE_CUSTOM.y * 0.55, INSTANCE_CUSTOM.y, age);
	sang = INSTANCE_CUSTOM.w;
	fond = COLOR.r;
	float haut = INSTANCE_CUSTOM.z * reste * smoothstep(-0.01, 0.07, age);
	VERTEX.y *= haut;
	NORMAL = normalize(vec3(NORMAL.x * haut, max(NORMAL.y, 0.02), NORMAL.z * haut));  // la pente suit la hauteur
	VERTEX *= step(0.02, reste);
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = texture(neige, p.xz / 3.5).rgb;
	c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, teinte.w) * teinte.rgb;
	c = mix(c, c * creux_teinte * 1.6, fond * reste);
	float grain = texture(neige, p.xz * 1.7).r;
	c = mix(c, sang_teinte * (0.5 + grain), smoothstep(0.15, 0.6, sang * (0.35 + fond) * (0.5 + grain)) * reste);
	ALBEDO = c;
	EMISSION = c * 0.1;
	ROUGHNESS = 1.0;
}
