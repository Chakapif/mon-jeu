extends SceneTree
## =============================================================================
## gnipa_relief.gd — Fabrique le relief du monde de glace « gnipa »
## =============================================================================
##   godot --headless --path . -s outils/mondes/gnipa_relief.gd
## Écrit, au format commun des mondes (un pixel par mètre) :
##   assets/mondes/gnipa/relief.exr    hauteurs en mètres
##   assets/mondes/gnipa/matieres.png  rouge terre, vert roche, bleu végétation,
##                                     alpha neige ; rien des quatre = glace bleue
##   assets/mondes/gnipa/creux.png     blanc : plus bas que ce qui l'entoure
## Le plan du monde est ici : un belvédère au sud, un toboggan de glace, un fjord
## gelé coupé de crevasses, une montée, puis la cour ronde devant la caverne.
## x va vers l'est, z vers le sud, 0,0 est au milieu du fjord.

const COTE := 320
const DOSSIER := "res://assets/mondes/gnipa/"

const HAUT_BELVEDERE := 44.0
const HAUT_FJORD := 8.0
const HAUT_COUR := 18.0
const FOND_CREVASSE := -17.0

const COUR := Vector2(0, -72)
const RAYON_COUR := 28.0

## Deux crevasses en travers du fjord. Chacune laisse un passage à un bout, et se
## saute d'un dash bien placé.
const CREVASSES := [
	[[Vector2(-44, 4), Vector2(-26, -1), Vector2(-9, 2), Vector2(6, -3), Vector2(15, -2)], 2.5],
	[[Vector2(-13, -17), Vector2(2, -15), Vector2(17, -19), Vector2(44, -14)], 2.3],
]

var _gros := FastNoiseLite.new()
var _fin := FastNoiseLite.new()
var _cretes := FastNoiseLite.new()


func _initialize() -> void:
	_regler(_gros, 11, 0.018, 4)
	_regler(_fin, 12, 0.11, 3)
	_regler(_cretes, 13, 0.0085, 4)
	_cretes.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var n := COTE + 1
	var relief := Image.create_empty(n, n, false, Image.FORMAT_RF)
	var matieres := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	for j in n:
		for i in n:
			var p := Vector2(i - COTE / 2.0, j - COTE / 2.0)
			relief.set_pixel(i, j, Color(_hauteur(p), 0, 0))
	for j in n:
		for i in n:
			matieres.set_pixel(i, j, _matiere(Vector2(i - COTE / 2.0, j - COTE / 2.0), _pente(relief, i, j)))
	var creux := Image.create_empty(n, n, false, Image.FORMAT_L8)
	for j in n:
		for i in n:
			var autour := (relief.get_pixel(maxi(i - 4, 0), j).r + relief.get_pixel(mini(i + 4, COTE), j).r \
				+ relief.get_pixel(i, maxi(j - 4, 0)).r + relief.get_pixel(i, mini(j + 4, COTE)).r) / 4.0
			var c := clampf((autour - relief.get_pixel(i, j).r) / 7.0, 0.0, 1.0)
			creux.set_pixel(i, j, Color(c, c, c))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	var e1 := relief.save_exr(DOSSIER + "relief.exr", true)
	var e2 := matieres.save_png(DOSSIER + "matieres.png")
	var e3 := creux.save_png(DOSSIER + "creux.png")
	print("relief %s, matières %s, creux %s, %d x %d" % [error_string(e1), error_string(e2), error_string(e3), n, n])
	quit(0 if e1 == OK and e2 == OK and e3 == OK else 1)


func _regler(bruit: FastNoiseLite, graine: int, frequence: float, octaves: int) -> void:
	bruit.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	bruit.seed = graine
	bruit.frequency = frequence
	bruit.fractal_octaves = octaves


# Distance au bord de ce qui se parcourt : négative dedans.
func _bord(p: Vector2) -> float:
	# Rien de droit dans une montagne : hors de la cour, le tracé ondule.
	var libre := smoothstep(0.0, 9.0, p.distance_to(COUR) - RAYON_COUR)
	p += Vector2(_gros.get_noise_2dv(p), _gros.get_noise_2dv(p + Vector2(300, 90))) * 13.0 * libre
	var fjord := (p - Vector2(0, 17)).abs() - Vector2(17, 16)
	return [
		p.distance_to(Vector2(0, 118)) - 13.0,
		_au_segment(p, Vector2(0, 112), Vector2(4, 86)) - 5.0,
		_au_segment(p, Vector2(4, 86), Vector2(-3, 52)) - 5.5,
		Vector2(maxf(fjord.x, 0), maxf(fjord.y, 0)).length() + minf(maxf(fjord.x, fjord.y), 0) - 23.0,
		_au_segment(p, Vector2(2, -18), Vector2(0, -48)) - 7.5,
		p.distance_to(COUR) - RAYON_COUR,
		_au_segment(p, COUR + Vector2(0, -RAYON_COUR + 2), COUR + Vector2(0, -46)) - 6.0,
	].min() + _fin.get_noise_2dv(p * 0.7) * 1.6 * libre


func _au_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))


func _plancher(z: float) -> float:
	if z > 40.0:
		# Le toboggan : raide au départ, il s'adoucit en arrivant sur le fjord.
		return lerpf(HAUT_FJORD, HAUT_BELVEDERE, smoothstep(0.0, 1.0, clampf((z - 48.0) / 58.0, 0, 1)))
	return lerpf(HAUT_COUR, HAUT_FJORD, smoothstep(0.0, 1.0, clampf((z + 46.0) / 24.0, 0, 1)))


func _hauteur(p: Vector2) -> float:
	var bord := _bord(p)
	var plancher := _plancher(p.y)
	var h := plancher
	# Des congères, sauf dans la cour (plate : on s'y bat) et sur la glace du toboggan.
	var calme := smoothstep(RAYON_COUR + 6.0, RAYON_COUR - 2.0, p.distance_to(COUR))
	calme = maxf(calme, smoothstep(46.0, 56.0, p.y) * smoothstep(112.0, 104.0, p.y) * 0.8)
	h += (maxf(_gros.get_noise_2dv(p * 1.6), 0.0) * 1.3 * smoothstep(-9.0, -1.0, bord) + _fin.get_noise_2dv(p) * 0.16) * (1.0 - calme)
	if bord > 0.0:
		# La paroi : un pied raide, puis la montagne.
		var pied := (12.0 + 6.0 * _gros.get_noise_2dv(p * 0.8)) * smoothstep(0.0, 6.0, bord)
		var pente := maxf(bord - 5.0, 0.0)
		# De grandes arêtes, puis des vires : la paroi monte par marches.
		var masse := pente * (0.70 + 0.55 * _gros.get_noise_2dv(p * 0.45)) + (_cretes.get_noise_2dv(p) * 0.5 + 0.5) * minf(pente * 0.9, 46.0)
		var marche := 9.0
		var etage := floorf(masse / marche) + smoothstep(0.35, 0.95, fposmod(masse / marche, 1.0))
		h += pied + lerpf(masse, etage * marche, 0.55) + _fin.get_noise_2dv(p * 0.8) * minf(bord * 0.25, 1.3)
	for crevasse: Array in CREVASSES:
		h = lerpf(h, minf(h, FOND_CREVASSE), _dans_la_crevasse(p, crevasse) * smoothstep(3.0, -1.0, bord))
	return clampf(h, -19.0, 170.0)


func _dans_la_crevasse(p: Vector2, crevasse: Array) -> float:
	var d := INF
	for i in crevasse[0].size() - 1:
		d = minf(d, _au_segment(p, crevasse[0][i], crevasse[0][i + 1]))
	d += _fin.get_noise_2dv(p * 0.9) * 0.9
	return smoothstep(crevasse[1] + 0.35, crevasse[1] - 0.35, d)


func _pente(relief: Image, i: int, j: int) -> float:
	var a := relief.get_pixel(maxi(i - 1, 0), j).r - relief.get_pixel(mini(i + 1, COTE), j).r
	var b := relief.get_pixel(i, maxi(j - 1, 0)).r - relief.get_pixel(i, mini(j + 1, COTE)).r
	return Vector2(a, b).length() / 2.0


func _matiere(p: Vector2, pente: float) -> Color:
	var bord := _bord(p)
	var taches := _gros.get_noise_2dv(p * 2.2) + _fin.get_noise_2dv(p * 0.8) * 0.35
	# La glace bleue : le toboggan, le milieu du fjord, et des plaques dans la cour.
	var glace := smoothstep(-1.5, -4.0, bord) * smoothstep(38.0, 48.0, p.y) * smoothstep(110.0, 105.0, p.y)
	glace = maxf(glace, smoothstep(-6.0, -11.0, bord + (taches + 0.12) * 26.0) * smoothstep(-30.0, -20.0, p.y) * smoothstep(60.0, 48.0, p.y))
	var au_centre := p.distance_to(COUR)
	glace = maxf(glace, smoothstep(0.02, 0.18, taches + 0.16) * smoothstep(RAYON_COUR - 3.0, RAYON_COUR - 8.0, au_centre))
	for crevasse: Array in CREVASSES:
		glace = maxf(glace, _dans_la_crevasse(p, crevasse))
	var roche := smoothstep(1.0, 1.7, pente) * (1.0 - glace)
	return Color(0, roche, 0, (1.0 - glace) * (1.0 - roche))
