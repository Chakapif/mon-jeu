extends SceneTree
## =============================================================================
## photo_rien_ne_depasse.gd — Vu de l'intérieur, au pire moment du geste
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_rien_ne_depasse.gd -- dossier
## Le grand siège seul (banc.gd), l'heure arrêtée. La brute du bélier frappe la grande porte
## fermée, le héros juste derrière ; l'œil est dans la cour. À chaque image, le point le plus
## avancé de son corps et de son arme est mesuré (le_plus_avance.gd) ; l'image gardée est celle
## où il va le plus loin (porte.jpg). Puis la brute de la herse contre la herse baissée
## (herse.jpg). Les mesures sont écrites au journal et dans mesures.txt.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const LePlusAvance := preload("res://scripts/le_plus_avance.gd")
const TAILLE := Vector2i(1280, 720)

var _dossier := "photos"
var _nuit: Node3D
var _heros: CharacterBody3D
var _oeil: Camera3D
var _mesures: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	var banc := Banc.new()
	root.add_child(banc)
	current_scene = banc
	_nuit = banc.nuit
	_heros = banc.heros
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	_nuit.set_physics_process(false)
	_heros.set_physics_process(false)
	_oeil = Camera3D.new()
	banc.add_child(_oeil)
	_oeil.fov = 62.0
	_oeil.make_current()
	# La grande porte : le héros collé au battant, comme pour poser un étai.
	_heros.global_position = Vector3(12.4, 0.1, -3.7)
	_nuit.belier.venir()
	_nuit.belier._arriver()
	_nuit.belier.set_physics_process(false)
	var brute: CharacterBody3D = _nuit.belier.brute
	brute.tours = null
	brute.global_position = Vector3(12.4, 0.1, -7.0)
	_oeil.global_position = Vector3(15.2, 2.2, 0.6)
	_oeil.look_at(Vector3(12.2, 1.9, -4.5))
	await _le_pire("porte", brute, _face_du_dedans(_nuit.porte), 16.0)
	brute.queue_free()
	# La herse : la brute qui vient la soulever, et les soldats qui la frappent.
	var herse: Node3D = _nuit.suite.herse
	herse.lacher()
	herse._brute_dans = 1.0e9
	for i in 60:
		await physics_frame
	_heros.global_position = Vector3(-12.0, 0.1, 46.8)
	var golem: CharacterBody3D = _nuit.creer("squelette_golem", Vector3(-12.3, 0.1, 43.6), "photo")
	golem.tours = null
	_nuit.envoyer(golem, null)
	_oeil.global_position = Vector3(-9.6, 2.3, 50.6)
	_oeil.look_at(Vector3(-12.0, 1.6, 45.6))
	await _le_pire("herse", golem, _face_du_dedans(herse._grille), 14.0, herse)
	var texte := FileAccess.open(_dossier.path_join("mesures.txt"), FileAccess.WRITE)
	texte.store_string("\n".join(_mesures) + "\n")
	texte.close()
	quit(0)


# Garde l'image où il va le plus loin vers la cour.
func _le_pire(nom: String, qui: CharacterBody3D, face: float, duree_s: float, herse: Node3D = null) -> void:
	var pire := -INF
	var quand := 0.0
	var geste := ""
	for i in roundi(duree_s * 60.0):
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()
		if herse != null:
			herse.pas(1.0 / 60.0)
		if i % 2 != 0 or not is_instance_valid(qui):
			continue
		var bout := LePlusAvance.mesurer(qui, Vector3.BACK)
		if bout["loin"] > pire + 0.005 or i == 0:
			pire = bout["loin"]
			quand = i / 60.0
			geste = "%s à %.2f s" % [qui.lecteur.current_animation, qui.lecteur.current_animation_position]
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(_dossier.path_join(nom + ".jpg"), 0.9)
	var ligne := "%s : le plus avancé à %+.2f m de la face du dedans, à %.1f s (%s)" % [nom, pire - face, quand, geste]
	_mesures.append(ligne)
	print(ligne)
	root.get_node("Debug").noter("siege", "photo " + ligne)


# La face de ses boîtes tournée vers la cour (+z).
func _face_du_dedans(corps: Node) -> float:
	var face := -INF
	for forme: CollisionShape3D in corps.find_children("*", "CollisionShape3D", true, false):
		if not forme.disabled and forme.shape != null and forme.get_parent() is PhysicsBody3D:
			face = maxf(face, (forme.global_transform * forme.shape.get_debug_mesh().get_aabb()).end.z)
	return face
