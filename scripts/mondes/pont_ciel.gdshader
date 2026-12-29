shader_type sky;
// Le ciel du pont des mille sabres : une vraie nuit étoilée, et une lune énorme avec son halo.
// Dans le ciel, elle passe toute seule derrière les collines et ne se rapproche jamais.
uniform sampler2D ciel : filter_linear, repeat_enable;  // racine carrée de la moitié : voir pont_des_sabres_images.py
uniform sampler2D lune : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 lune_vers = vec3(0.90, 0.39, -0.19);
uniform float lune_degres = 3.9;       // rayon
uniform float lune_force = 1.0;
uniform float halo_degres = 15.0;
uniform vec3 halo : source_color = vec3(0.62, 0.72, 0.92);
uniform float halo_force = 0.42;
uniform float force = 0.5;
uniform vec3 teinte = vec3(0.60, 0.66, 0.68);

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 c = textureLod(ciel, vec2(atan(d.x, -d.z) / TAU + 0.5, acos(clamp(d.y, -1.0, 1.0)) / PI), 0.0).rgb;
	c = c * c * 2.0 * force * teinte;
	vec3 vers = normalize(lune_vers);
	float loin = degrees(acos(clamp(dot(d, vers), -1.0, 1.0)));
	c += halo * pow(clamp(1.0 - loin / halo_degres, 0.0, 1.0), 2.6) * halo_force;
	if (loin < lune_degres * 1.05) {
		vec3 cote = normalize(cross(vec3(0.0, 1.0, 0.0), vers));
		vec3 haut = cross(vers, cote);
		float r = sin(radians(lune_degres));
		vec4 disque = textureLod(lune, vec2(-dot(d, cote), -dot(d, haut)) / r * 0.5 + 0.5, 0.0);
		c = mix(c, disque.rgb * lune_force, disque.a);
	}
	COLOR = c;
}
