extends SceneTree
## =============================================================================
## photo_eglise.gd — L'église noire dans la vraie carte d'essai : quatre vues sur une planche
## =============================================================================
##   godot --path . -s res://outils/photo_eglise.gd -- planche_eglise.jpg
## Vues : l'allée de loin, la porte, la nef vers la lampe, la nef vers la porte avec un Veillé levé.
## Le repère est celui du lieu (eglise_noire.json) : la porte vers +z, la lampe vers +x.

const Cartes := preload("res://scripts/cartes.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const Veille := preload("res://scripts/lieux/eglise/veille.gd")
## Héros (x, z), œil (x, y, z), visé (x, y, z), dans le repère du lieu.
const VUES := [
	[Vector2(0.0, 30.0), Vector3(0.0, 4.5, 52.0), Vector3(-2.0, 3.0, 5.0)],
	[Vector2(-4.0, 9.0), Vector3(-6.5, 2.2, 13.0), Vector3(-4.0, 1.5, 4.0)],
	[Vector2(-4.0, 4.0), Vector3(-8.8, 2.4, 4.4), Vector3(9.0, 1.4, -0.5)],
	[Vector2(-4.0, 4.0), Vector3(8.6, 2.6, -1.0), Vector3(-6.0, 1.0, 2.0)],
]
const LARGE := 960
const HAUT := 540

var _sortie := "planche_eglise.jpg"


func _initialize() -> void:
	for mot in OS.get_cmdline_user_args():
		if mot.ends_with(".jpg") or mot.ends_with(".png"):
			_sortie = mot
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	for nom in ["vagues", "horloge_du_monde"]:
		Catalogue.forcer_systeme(nom, false)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 90:
		await process_frame
	var lieu := Lieu.trouver(self, "eglise_noire")
	if lieu == null:
		print("[ECHEC] pas d'église sur la carte d'essai")
		quit(1)
		return
	for i in 600:
		if lieu._pret:
			break
		await process_frame
	var joueur: CharacterBody3D = current_scene.get_node("Player")
	for couche in current_scene.find_children("*", "CanvasLayer", true, false):
		couche.visible = false
	var appareil := Camera3D.new()
	appareil.fov = 62.0
	current_scene.add_child(appareil)
	var planche := Image.create(LARGE * 2, HAUT * 2, false, Image.FORMAT_RGB8)
	for i in VUES.size():
		var vue: Array = VUES[i]
		joueur.velocity = Vector3.ZERO
		joueur.global_position = lieu.to_global(Vector3(vue[0].x, 0.2, vue[0].y))
		joueur.reset_physics_interpolation()
		if i == 3:
			await _lever_un_veille(lieu)
		appareil.global_position = lieu.to_global(vue[1])
		appareil.look_at(lieu.to_global(vue[2]), Vector3.UP)
		appareil.make_current()
		for n in 40:
			await process_frame
		var image := root.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		image.resize(LARGE, HAUT, Image.INTERPOLATE_LANCZOS)
		planche.blit_rect(image, Rect2i(0, 0, LARGE, HAUT), Vector2i((i % 2) * LARGE, (i / 2) * HAUT))
		print("vue %d : héros %s, étape %s" % [i, joueur.global_position, lieu.etape])
	planche.save_jpg(_sortie, 0.88)
	print("planche : ", _sortie)
	quit(0)


# Un Veillé debout au milieu de la nef, figé : celui qu'on regarde ne bouge pas.
func _lever_un_veille(lieu: Node3D) -> void:
	lieu.passer_a("eveil")
	for n in 10:
		await process_frame
	if lieu.veilles.is_empty():
		return
	var v: Node = lieu.veilles[0]
	v._corps.global_position = lieu.to_global(Vector3(-1.0, 0.05, 1.0))
	if v.temps == Veille.Temps.ASSIS:
		v._se_lever()
