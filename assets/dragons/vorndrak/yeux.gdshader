shader_type spatial;
// Les yeux de Vorndrak : un rouge profond qui couve sous l'arcade, fendu d'une pupille noire. En plein
// jour, un œil sombre et mouillé ; dans l'ombre, on ne voit plus que lui. UV : l'œil de coin à coin.

uniform vec3 braise : source_color = vec3(0.40, 0.004, 0.003);
uniform vec3 coeur : source_color = vec3(0.80, 0.035, 0.008);  // au ras de la pupille seulement
uniform float force = 1.0;
uniform float pupille = 0.10;   // demi-largeur de la fente, en parts de hauteur d'œil
uniform float forme = 2.0;      // l'œil est deux fois plus long que haut

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(forme, 1.0);
	float loin = length(p * vec2(0.82, 1.0));
	float tour = atan(p.y, p.x);
	float fibres = 0.62 + 0.22 * sin(tour * 23.0 + sin(tour * 7.0) * 2.0) + 0.16 * sin(tour * 41.0 + loin * 9.0);
	float fente = smoothstep(0.0, 0.07, abs(p.x) - pupille * (1.0 - p.y * p.y * 0.9));
	float iris = 1.0 - smoothstep(0.72, 1.25, loin);
	float couve = 0.88 + 0.12 * sin(TIME * 1.7);  // il respire, à peine
	vec3 feu = mix(braise, coeur, 0.55 * exp(-loin * 3.2));
	ALBEDO = mix(vec3(0.012, 0.004, 0.004), braise * 0.35, iris * fente);
	ROUGHNESS = 0.18;
	SPECULAR = 0.5;
	EMISSION = feu * force * couve * iris * fente * fibres;
}
