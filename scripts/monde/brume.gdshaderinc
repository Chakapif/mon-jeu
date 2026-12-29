// La brume au pied des montagnes : elle ne monte que du sol bas et lointain. Le brouillard de
// Godot (ambiance.gd) épaissit avec la distance seule ; celle-ci laisse les sommets nets.
uniform vec4 brume = vec4(0.0);                        // couleur, puis force ; 0 : aucune
uniform vec4 brume_ou = vec4(90.0, 320.0, 5.0, 60.0);  // commence et finit à (m), pleine sous, nulle au-dessus de (m)

float lire_la_brume(vec3 monde, float distance_m) {
	float nappe = 14.0 * sin(monde.x * 0.013 + 2.0 * sin(monde.z * 0.009)) * sin(monde.z * 0.017 + 1.3);
	return brume.a * smoothstep(brume_ou.x, brume_ou.y, distance_m)
		* (1.0 - smoothstep(brume_ou.z, brume_ou.w, monde.y + nappe));
}
