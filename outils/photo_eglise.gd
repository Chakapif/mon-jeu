extends SceneTree
## =============================================================================
## photo_eglise.gd — L'église noire dans la vraie carte d'essai : trois vues sur une planche
## =============================================================================
##   godot --path . -s res://outils/photo_eglise.gd -- planche_eglise.jpg
## Trois vues : l'église depuis l'allée, le héros devant ; la nef vers la lampe ; la nef vers la porte avec un
## Veillé levé. Côte à côte sur la planche, et chacune seule en 1280 de large (planche_eglise_1.jpg, _2, _3).
## Le repère est celui du lieu (eglise_noire.json) : la porte vers +z, la lampe vers +x.

const Cartes := preload("res://scripts/cartes.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const Veille := preload("res://scripts/lieux/eglise/veille.gd")
## Héros (x, z), œil (x, y, z), visé (x, y, z), dans le repère du lieu.
const VUES := [
	[Vector2(1.0, 17.0), Vector3(3.0, 2.6, 24.5), Vector3(0.0, 5.5, 0.0)],
	[Vector2(-0.1, 4.8), Vector3(-6.0, 2.6, 0.0), Vector3(5.7, 1.4, 0.0)],
	[Vector2(-0.1, 4.8), Vector3(5.4, 2.6, -1.2), Vector3(-5.0, 1.0, 1.0)],
]
## « seuil » après le nom : le passage de la porte, du dehors puis du dedans.
const VUES_SEUIL := [
	[Vector2(-0.1, 8.8), Vector3(1.6, 2.2, 13.5), Vector3(-0.1, 1.0, 6.5)],
	[Vector2(-0.1, 4.7), Vector3(2.6, 2.1, 1.2), Vector3(-0.1, 1.0, 6.5)],
]
const LARGE := 800
const HAUT := 450
const SEULE_LARGE := 1280

var _sortie := "planche_eglise.jpg"
var _vues: Array = VUES
var _seuil := false


func _initialize() -> void:
	for mot in OS.get_cmdline_user_args():
		if mot.ends_with(".jpg") or mot.ends_with(".png"):
			_sortie = mot
		if mot == "seuil":
			_seuil = true
			_vues = VUES_SEUIL
	if _sortie.get_base_dir() != "":
		DirAccess.make_dir_recursive_absolute(_sortie.get_base_dir())
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	for nom in ["vagues", "horloge_du_monde", "meteorites"]:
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
	var planche := Image.create(LARGE * _vues.size(), HAUT, false, Image.FORMAT_RGB8)
	for i in _vues.size():
		var vue: Array = _vues[i]
		joueur.velocity = Vector3.ZERO
		joueur.global_position = lieu.to_global(Vector3(vue[0].x, 0.2, vue[0].y))
		joueur.reset_physics_interpolation()
		var vers: Vector3 = lieu.global_position - joueur.global_position
		joueur.cap = atan2(vers.x, vers.z)  # il regarde l'église
		if i == _vues.size() - 1 and not _seuil:
			await _lever_un_veille(lieu)
		appareil.global_position = lieu.to_global(vue[1])
		appareil.look_at(lieu.to_global(vue[2]), Vector3.UP)
		appareil.make_current()
		for n in 40:
			await process_frame
		var image := root.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		var seule := image.duplicate() as Image
		seule.resize(SEULE_LARGE, roundi(SEULE_LARGE * float(image.get_height()) / image.get_width()), Image.INTERPOLATE_LANCZOS)
		seule.save_jpg(_sortie.get_basename() + "_%d.jpg" % (i + 1), 0.9)
		image.resize(LARGE, HAUT, Image.INTERPOLATE_LANCZOS)
		planche.blit_rect(image, Rect2i(0, 0, LARGE, HAUT), Vector2i(i * LARGE, 0))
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
	v._corps.global_position = lieu.to_global(Vector3(-2.0, 0.05, 0.5))
	if v.temps == Veille.Temps.ASSIS:
		v._se_lever()
