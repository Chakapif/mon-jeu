extends SceneTree
## =============================================================================
## photo_ligne_effets.gd — La ligne d'effets sous la barre fine des boss, en images
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_ligne_effets.gd -- planche.jpg
## Sur la carte d'essai, avec tout l'écran du jeu et le cadre de la cible : un boss et deux
## effets (la vue entière, puis le haut de l'écran en vraie grandeur), trois boss côte à côte,
## puis le même haut d'écran en 1920x1080. N'écrit que l'image demandée.
## Hors liste (TOUS_LES_OUTILS.md) tant que le chantier des effets visibles n'est pas fini.

const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1280, 720)
const GRANDE := Vector2i(1920, 1080)
const LARGEUR := 960       # la planche
const HAUT_PX := 100.0     # la bande du haut de l'écran gardée, en pixels de l'interface
const BarreBoss := preload("res://scripts/barre_boss.gd")
const LigneEffets := preload("res://scripts/ligne_effets.gd")

var _joueur: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var sortie: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "ligne_effets.jpg"
	root.size = TAILLE
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_joueur = current_scene.get_node("Player")
	_joueur.get_node("StatsVitales").invincible = true
	await _attendre(3.0)
	var cible: CanvasLayer = _joueur.get_node("Ciblage")._cadre
	cible.montrer("Garm", 620, 1000)
	var bandes: Array[Image] = []
	var garm := _barre("Garm", 620, 1000)
	var effets := [[garm, "Étranglé", "etrangle", 4.0], [garm, "À découvert", "a_decouvert", 7.0]]
	_montrer(effets)
	var vue := await _photo("1280x720, un boss, deux effets")
	bandes.append(_haut(vue))
	vue.resize(LARGEUR, LARGEUR * TAILLE.y / TAILLE.x, Image.INTERPOLATE_LANCZOS)
	bandes.push_front(vue)
	var vorndrak := _barre("Vorndrak", 300, 1000)
	var cethiel := _barre("Cethiel", 880, 1000)
	var a_trois := effets + [[vorndrak, "Brûle", "brule", 3.0], [vorndrak, "Armure brisée", "armure_brisee", 12.0],
		[cethiel, "Étourdi", "etourdi", 2.0], [cethiel, "Maudit", "maudit", 9.0]]
	_montrer(a_trois)
	bandes.append(_haut(await _photo("1280x720, trois boss")))
	vorndrak.free()
	cethiel.free()
	root.size = GRANDE
	await _attendre(0.5)
	_montrer(effets)
	bandes.append(_haut(await _photo("1920x1080, un boss, deux effets")))
	var hauteur := 0
	for bande: Image in bandes:
		hauteur += bande.get_height() + 4
	var planche := Image.create(LARGEUR, hauteur, false, Image.FORMAT_RGB8)
	planche.fill(Color(0.1, 0.1, 0.1))
	var y := 0
	for bande: Image in bandes:
		planche.blit_rect(bande, Rect2i(Vector2i.ZERO, bande.get_size()), Vector2i((LARGEUR - bande.get_width()) / 2, y))
		y += bande.get_height() + 4
	planche.save_jpg(sortie, 0.9)
	print("planche : ", sortie)
	quit()


func _barre(nom: String, pv: int, pv_max: int) -> CanvasLayer:
	var barre := BarreBoss.new()
	current_scene.add_child(barre)
	barre.definir(nom, pv_max)
	barre.actualiser(pv)
	barre.visible = true
	return barre


func _montrer(effets: Array) -> void:
	for effet: Array in effets:
		LigneEffets.montrer(effet[0], effet[1], effet[2], effet[3])


# Le haut de l'écran, au centre, en vraie grandeur : là où sont les barres et leurs effets.
func _haut(image: Image) -> Image:
	var echelle := float(image.get_width()) / TAILLE.x
	var largeur := mini(LARGEUR, image.get_width())
	return image.get_region(Rect2i((image.get_width() - largeur) / 2, 0, largeur, roundi(HAUT_PX * echelle)))


func _photo(quoi: String) -> Image:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	print("vue : %s (%d x %d)" % [quoi, image.get_width(), image.get_height()])
	return image


func _attendre(secondes: float) -> void:
	for i in ceili(secondes * 60.0):
		await physics_frame
