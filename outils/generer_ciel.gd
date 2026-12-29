extends SceneTree
## =============================================================================
## generer_ciel.gd — Prépare les images du ciel spatial (assets/ciel/)
## =============================================================================
##   godot --headless --path . -s res://outils/generer_ciel.gd -- --source=DOSSIER
## DOSSIER contient les originaux de la NASA (adresses dans assets/ciel/SOURCES.md) :
## starmap_2020_4k.exr, PIA07782.jpg et lroc_color_poles_1k.jpg.
## Écrit :
##  - etoiles.webp : la vraie Voie lactée, éclaircie (l'original est trop sombre) ;
##    à passer ensuite dans outils/adoucir_etoiles.py, qui en retire les étoiles ;
##  - nebuleuse.png : trois nappes de nuages calculées (rouge, vert, bleu = une
##    nappe chacun) ; leurs couleurs sont dans scripts/bdd/data/ambiance.json ;
##  - geante.webp et lune.webp : les cartes des planètes.
## À relancer seulement pour changer ces images.

const SORTIE := "res://assets/ciel/"
const TAILLE_NEBULEUSE := Vector2i(1024, 512)


func _initialize() -> void:
	var source := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--source="):
			source = argument.trim_prefix("--source=")
	if not DirAccess.dir_exists_absolute(source):
		push_error("generer_ciel.gd : --source=DOSSIER manque ou n'existe pas")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(SORTIE)
	_etoiles(source.path_join("starmap_2020_4k.exr"))
	_nebuleuse()
	_planete(source.path_join("PIA07782.jpg"), "geante.webp")
	_planete(source.path_join("lroc_color_poles_1k.jpg"), "lune.webp")
	quit()


func _planete(chemin: String, nom: String) -> void:
	var image := Image.load_from_file(chemin)
	image.resize(1024, 512, Image.INTERPOLATE_LANCZOS)
	image.save_webp(SORTIE + nom, true, 0.9)


# La lumière de l'original est réelle (linéaire) : on l'encode pour l'écran, on
# retire le voile gris du fond et on garde les étoiles.
func _etoiles(chemin: String) -> void:
	var image := Image.load_from_file(chemin)
	image.convert(Image.FORMAT_RGBF)
	var lu := image.get_data().to_float32_array()
	var ecrit := PackedByteArray()
	ecrit.resize(lu.size())
	for i in lu.size():
		ecrit[i] = clampi(int(255.0 * (pow(lu[i], 0.4545) * 1.12 - 0.075)), 0, 255)
	Image.create_from_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGB8,
		ecrit).save_webp(SORTIE + "etoiles.webp", true, 0.9)


func _bruit(graine: int, frequence: float, octaves: int) -> FastNoiseLite:
	var bruit := FastNoiseLite.new()
	bruit.seed = graine
	bruit.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	bruit.frequency = frequence
	bruit.fractal_type = FastNoiseLite.FRACTAL_FBM
	bruit.fractal_octaves = octaves
	return bruit


# Lu dans la boule, pas sur l'image à plat : ni couture ni étirement aux pôles.
# Le premier bruit tord la lecture du second : c'est ce qui fait les volutes.
func _nebuleuse() -> void:
	var torsion := _bruit(7, 1.3, 3)
	var nappes := [_bruit(11, 1.6, 6), _bruit(47, 2.0, 6), _bruit(83, 2.6, 6)]
	var grands := [_bruit(5, 0.7, 2), _bruit(29, 0.8, 2), _bruit(61, 0.8, 2)]
	var image := Image.create_empty(TAILLE_NEBULEUSE.x, TAILLE_NEBULEUSE.y, false, Image.FORMAT_RGB8)
	for y in TAILLE_NEBULEUSE.y:
		var phi := PI * (y + 0.5) / TAILLE_NEBULEUSE.y
		for x in TAILLE_NEBULEUSE.x:
			var theta := TAU * (x + 0.5) / TAILLE_NEBULEUSE.x
			var p := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
			var tordu := p + 0.55 * Vector3(torsion.get_noise_3dv(p),
				torsion.get_noise_3dv(p + Vector3(5.2, 1.3, 9.7)), torsion.get_noise_3dv(p + Vector3(-3.1, 7.9, 2.4)))
			var valeurs := []
			for k in 3:
				var fin: float = nappes[k].get_noise_3dv(tordu)
				var ou := smoothstep(-0.25, 0.5, grands[k].get_noise_3dv(p))
				var crete := pow(1.0 - minf(absf(fin) * 2.2, 1.0), 3.0)
				valeurs.append(clampf(ou * (smoothstep(-0.35, 0.6, fin) * 0.8 + crete * 0.25), 0.0, 1.0))
			image.set_pixel(x, y, Color(valeurs[0], valeurs[1], valeurs[2]))
	image.save_png(SORTIE + "nebuleuse.png")
