extends SceneTree
## =============================================================================
## film.gd — La base d'un film : la carte, les titres, les fondus, la caméra
## =============================================================================
## Un scénario en hérite et ne remplit que raconter() (exemple : scenarios/premier_film.gd,
## explications : LISEZMOI.md). Rien d'ici ne sert au jeu.
## À disposition dans un scénario :
##   carte, joueur, donnees (l'autoload « Joueur »)
##   pilote.aller(self, but, 1.5, 12.0)    il marche en contournant les arbres et les murs
##   textes.annoncer(nom, effet, geste)    un petit texte dans le coin
##   camera.suivre(qui) / camera.fixe(…) / camera.rendre()    la caméra d'observateur
##   titrer(), secondes(), attendre(), placer(), fondu(), couper(), verifier()

const Cartes := preload("res://scripts/cartes.gd")
const Textes := preload("res://outils/films/textes_film.gd")
const Pilote := preload("res://outils/films/pilote_chemin.gd")
const CameraFilm := preload("res://outils/films/camera_film.gd")
const TOURNE_RAD_S := 2.2   # la vue ne tourne pas plus vite qu'une main sur la souris
const TEXTES_PX := 290.0    # sous le suivi des quêtes et les titres
const ACCUEIL_S := 6.0      # le temps que passent les messages d'accueil


## Le jeu filmé ne prend pas la souris de l'ordinateur.
class FausseSouris extends RefCounted:
	var mouse_mode := Input.MOUSE_MODE_VISIBLE
	func warp_mouse(_ou: Vector2) -> void:
		pass


var carte: Node
var joueur: CharacterBody3D
var donnees: Node
var pilote: Pilote
var textes: Textes
var camera: CameraFilm
## Vrai : la vue du joueur se remet dans le dos du héros. À éteindre si le pilote d'un
## combat tourne la vue lui-même.
var vue_derriere := true

var _noir: ColorRect
var _titre: Label
var _sous_titre: Label
var _titre_s := 0.0


# --- À remplir dans un scénario ----------------------------------------------------

## « jeu », « essai » ou « jeanzantest » (scripts/cartes.gd).
func quelle_carte() -> String:
	return "essai"


## Un système éteint dans le jeu, à allumer pour ce film (scripts/bdd/data/systemes.json).
func quel_systeme() -> String:
	return ""


## Avant la première image : le niveau du héros, son équipement, sa place.
func preparer() -> void:
	pass


## Le film.
func raconter() -> void:
	pass


# --- Déroulement --------------------------------------------------------------------

func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	if "--film" not in OS.get_cmdline_user_args():
		print("Passe par filmer.gd (mode d'emploi : outils/films/LISEZMOI.md) : lancé seul, un scénario pourrait changer ta sauvegarde.")
		quit(2)
		return
	seed(7)  # le même hasard à chaque prise, autant que possible
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 720)
	_dessiner_les_titres()
	donnees = root.get_node("Joueur")
	var fiche: Dictionary = Cartes.CARTES[quelle_carte()]
	Catalogue.choisir_reglages(fiche["reglages"])
	if quelle_carte() == "essai":
		Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # mourir rechargerait la carte
		Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	if quel_systeme() != "":
		Catalogue.forcer_systeme(quel_systeme(), true)
	donnees.reinitialiser()
	change_scene_to_file(fiche["scene"])
	for i in 1800:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready() and current_scene.has_node("Player"):
			break
	carte = current_scene
	joueur = carte.get_node("Player")
	textes = Textes.new()
	root.add_child(textes)
	textes.placer(TEXTES_PX)
	joueur.camera_rig.souris = FausseSouris.new()
	camera = CameraFilm.new()
	root.add_child(camera)
	camera.preparer(joueur, textes)
	pilote = Pilote.new(joueur)
	verifier("la carte des chemins est prête", await attendre(pilote.pret, 90.0))
	await secondes(ACCUEIL_S)
	await preparer()
	print("FILM debut %d" % Engine.get_process_frames())
	await fondu(0.0)
	await raconter()
	await fondu(1.0)
	pilote.arreter()
	print(pilote.bilan())
	print("FILM fin %d" % Engine.get_process_frames())
	quit()


func _process(delta: float) -> bool:
	if _titre_s > 0.0:
		_titre_s -= delta
		if _titre_s <= 0.0:
			_titre.visible = false
			_sous_titre.visible = false
	if vue_derriere and is_instance_valid(joueur) and camera != null and not camera.filme():
		var ecart := angle_difference(joueur.camera_rig.rotation.y, joueur.cap + PI)
		joueur.camera_rig.rotation.y += clampf(ecart * 3.0, -TOURNE_RAD_S, TOURNE_RAD_S) * delta
	return false


# --- Pour raconter --------------------------------------------------------------------

## Un titre posé sur l'image pendant [param duree] secondes. Le film continue.
func titrer(titre: String, sous_titre := "", duree := 5.0) -> void:
	_titre.text = titre
	_sous_titre.text = sous_titre
	_titre.visible = true
	_sous_titre.visible = true
	_titre_s = duree


func secondes(duree: float) -> void:
	for i in roundi(duree * Engine.physics_ticks_per_second):
		await physics_frame


## Attend que [param fini] rende vrai ; faux si [param limite] secondes passent avant.
## [param chaque] est appelé à chaque image physique : le pas d'un pilote, par exemple.
func attendre(fini: Callable, limite: float, chaque := Callable()) -> bool:
	for i in roundi(limite * Engine.physics_ticks_per_second):
		if fini.call():
			return true
		if chaque.is_valid():
			chaque.call()
		await physics_frame
	return false


## Fond noir : 1.0 pour finir une scène, 0.0 pour en ouvrir une. Une demi-seconde.
func fondu(vers: float) -> void:
	var de := _noir.color.a
	for i in 30:
		_noir.color.a = lerpf(de, vers, (i + 1) / 30.0)
		await physics_frame


## Un passage à retirer du film (préparation, attente) : couper(true) sur l'écran noir,
## puis couper(false). Sans ffmpeg, le passage reste, en noir.
func couper(debut: bool) -> void:
	print("COUPE %s %d" % ["debut" if debut else "fin", Engine.get_process_frames()])


## Écrit [OK] ou [ECHEC] dans le journal ; filmer.gd les montre à la fin.
func verifier(quoi: String, bon: bool) -> void:
	print("[%s] %s (image %d)" % ["OK" if bon else "ECHEC", quoi, Engine.get_process_frames()])


## Pose le héros sur le sol en [param ou], tourné vers [param vers].
func placer(ou: Vector3, vers: Vector3) -> void:
	joueur.global_position = sol(ou) + Vector3.UP * 0.1
	joueur.velocity = Vector3.ZERO
	joueur.cap = atan2(vers.x - ou.x, vers.z - ou.z)
	joueur.camera_rig.rotation.y = joueur.cap + PI
	joueur.reset_physics_interpolation()


## Le sol sous ce point, ou le point lui-même s'il n'y en a pas.
func sol(lieu: Vector3) -> Vector3:
	return camera.sol(lieu)


# --- Les titres --------------------------------------------------------------------

func _dessiner_les_titres() -> void:
	var couche := CanvasLayer.new()
	couche.layer = 110
	root.add_child(couche)
	_noir = ColorRect.new()
	_noir.color = Color.BLACK  # le chargement ne se voit pas
	_noir.set_anchors_preset(Control.PRESET_FULL_RECT)
	_noir.mouse_filter = Control.MOUSE_FILTER_IGNORE
	couche.add_child(_noir)
	_titre = _ligne(couche, 36, 0.262)
	_sous_titre = _ligne(couche, 20, 0.33)


func _ligne(couche: CanvasLayer, taille: int, haut: float) -> Label:
	var ligne := Label.new()
	ligne.add_theme_font_size_override("font_size", taille)
	ligne.add_theme_constant_override("outline_size", 9)
	ligne.add_theme_color_override("font_outline_color", Color.BLACK)
	ligne.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ligne.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ligne.anchor_left = 0.12
	ligne.anchor_right = 0.88
	ligne.anchor_top = haut
	ligne.anchor_bottom = haut
	ligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ligne.visible = false
	couche.add_child(ligne)
	return ligne
