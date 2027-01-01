extends SceneTree
## =============================================================================
## photo_ligne_effets.gd — La ligne d'effets sous la barre fine des boss, en images
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_ligne_effets.gd -- planche.jpg
## L'interface seule, sans la carte (la carte entière, dessinée sans carte graphique, ne tient
## pas en mémoire) : les vraies barres de boss, le vrai cadre de la cible, les réglages de la
## carte d'essai, sur trois fonds unis (ciel clair, neige, forêt sombre). L'écran entier en
## petit, puis le haut de l'écran en vraie grandeur : un boss et deux effets sur chaque fond,
## trois boss côte à côte, et le même haut d'écran en 1920x1080. N'écrit que l'image demandée.
## Hors liste (TOUS_LES_OUTILS.md) tant que le chantier des effets visibles n'est pas fini.

const TAILLE := Vector2i(1280, 720)
const GRANDE := Vector2i(1920, 1080)
const LARGEUR := 960       # la planche
const HAUT_PX := 100.0     # la bande du haut de l'écran gardée, en pixels de l'interface
const FONDS := {"ciel clair": Color(0.70, 0.81, 0.93), "neige": Color(0.93, 0.95, 0.97), "forêt sombre": Color(0.11, 0.15, 0.11)}
const BarreBoss := preload("res://scripts/barre_boss.gd")
const LigneEffets := preload("res://scripts/ligne_effets.gd")

var _scene: Node
var _fond: ColorRect


# Ce que barre_boss.gd demande au ciblage du héros : son cadre, et qui est visé.
class FauxCiblage extends Node:
	var _cadre: CanvasLayer

	func cible_actuelle() -> Node:
		return null


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var sortie: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "ligne_effets.jpg"
	root.size = TAILLE
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	_scene = Node.new()
	root.add_child(_scene)
	var derriere := CanvasLayer.new()
	derriere.layer = -10
	_scene.add_child(derriere)
	_fond = ColorRect.new()
	_fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	derriere.add_child(_fond)
	var ciblage := FauxCiblage.new()
	ciblage._cadre = load("res://scenes/cadre_cible.tscn").instantiate()
	ciblage.add_child(ciblage._cadre)
	ciblage.add_to_group("ciblage")
	_scene.add_child(ciblage)
	await _attendre(0.2)
	ciblage._cadre.montrer("Draugr", 620, 1000)
	var bandes: Array[Image] = []
	var garm := _barre("Garm", 620, 1000)
	var effets := [[garm, "Étranglé", "etrangle", 4.0], [garm, "À découvert", "a_decouvert", 7.0]]
	for nom: String in FONDS:
		_fond.color = FONDS[nom]
		_montrer(effets)
		var vue := await _photo("1280x720, un boss, deux effets, " + nom)
		bandes.append(_haut(vue))
		if bandes.size() == 1:
			vue.resize(LARGEUR / 2, LARGEUR / 2 * TAILLE.y / TAILLE.x, Image.INTERPOLATE_LANCZOS)
			bandes.push_front(vue)
	_fond.color = FONDS["ciel clair"]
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
	planche.fill(Color(0.3, 0.3, 0.3))
	var y := 0
	for bande: Image in bandes:
		planche.blit_rect(bande, Rect2i(Vector2i.ZERO, bande.get_size()), Vector2i((LARGEUR - bande.get_width()) / 2, y))
		y += bande.get_height() + 4
	planche.save_jpg(sortie, 0.92)
	print("planche : ", sortie)
	quit()


func _barre(nom: String, pv: int, pv_max: int) -> CanvasLayer:
	var barre := BarreBoss.new()
	_scene.add_child(barre)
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
