// Le vent de la rafale au ras du sol : de longues traînées de poussière arrachée, qui filent
// loin du Griffon. Le maillage (onde_dessin.gd) s'arrête net au bord de chaque abri.
// UV.x : 1 contre un abri, 0 loin de lui ; UV.y : où commence cet abri, en mètres.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 poudre : source_color = vec3(0.60, 0.57, 0.51);
uniform vec3 ilots[3];       // milieu (x, z) et rayon ; 0 : il n'est pas là
uniform float force = 0.0;   // de 0 à 1

varying vec2 place;
varying float contre;
varying float abri;

void vertex() {
	place = VERTEX.xz;
	contre = UV.x;
	abri = UV.y;
}

void fragment() {
	float pixel = max(length(dFdx(place)), length(dFdy(place)));
	float sol = 0.0;
	for (int i = 0; i < 3; i++) {
		sol = max(sol, smoothstep(0.0, 0.8, ilots[i].z - distance(place, ilots[i].xy)));
	}
	float r = length(place);
	float a = atan(place.y, place.x) / TAU;
	float flou = max(log2(pixel * 300.0), 0.0);
	float lente = textureLod(bruit, vec2(a * 60.0, r * 0.03 - TIME * 0.5), flou).b;
	float vite = textureLod(bruit, vec2(a * 130.0 + 0.37, r * 0.045 - TIME * 1.15), flou).b;
	float trainee = mix(lente, vite, 0.5);
	float claire = smoothstep(0.5, 0.74, trainee);
	float sombre = smoothstep(0.5, 0.3, trainee);
	// Il souffle par à-coups, qui courent vers le large.
	float coup = 0.75 + 0.25 * sin(r * 0.55 - TIME * 11.0);
	// Contre un abri, la poussière qui ne peut pas y entrer s'épaissit.
	float bourrelet = contre * contre * smoothstep(abri - 0.5, abri + 0.5, r);
	// Par paquets, qui courent avec le vent : de la poussière, pas des rayures.
	float paquet = textureLod(bruit, vec2(a * 22.0, r * 0.045 - TIME * 0.75), max(flou - 1.0, 0.0)).r;
	float dense = 0.3 + 0.95 * smoothstep(0.3, 0.65, paquet);
	float voile = force * sol * clamp((0.32 + 0.5 * claire + 0.3 * sombre) * coup * dense + 0.45 * bourrelet, 0.0, 0.88);
	// Il décape : la pierre s'assombrit entre les traînées. L'abri, lui, reste clair et immobile.
	ALBEDO = poudre * mix(0.95, 0.35, sombre) * (0.34 + 0.85 * claire + 0.45 * bourrelet) * voile;
	ALPHA = voile;
}
