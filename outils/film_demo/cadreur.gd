extends Node
## =============================================================================
## cadreur.gd — Choisit les moments à filmer d'une quête, et adoucit la vue du joueur
## =============================================================================
## Il ne touche ni au héros, ni aux ennemis, ni au pilote. Une image sur deux est dessinée (le jeu tourne à
## 60 pas par seconde, la vidéo à 30), et seulement pendant un moment fort :
##   MOMENT debut <image du film> <raison>   /   MOMENT fin <image du film>
## Raisons : etape (ce qu'il faut faire), combat, danger (vie sous 35 %), mort, fin.
## Adoucir : le pilote tourne la vue d'un coup ; seule l'image est tournée, la vue du jeu reste la sienne.

const Garde := preload("res://outils/film_demo/garde.gd")
const POLICE := preload("res://assets/polices/cinzel/Cinzel[wght].ttf")
const APRES := {"etape": 4.0, "combat": 3.0, "danger": 3.0, "mort": 4.0, "fin": 6.0}
const PRES := 16.0              # m : un ennemi qui se bat là, c'est un combat
const TOURNE := 3.2             # rad/s au plus, à l'image
const AU_PLUS_S := 260.0        # s dessinées : la place du disque

var pilote: SceneTree
var _garde: Node
var _n := 0
var _jusque := -1.0             # seconde de film jusqu'à laquelle on dessine
var _filme := false
var _dessinees := 0
var _etape := ""
var _pv := -1
var _pv_ennemis := {}
var _mort := false
var _ecoute := false
var _titre: CanvasLayer
var _titre_s := 3.6
var _sens := Quaternion.IDENTITY
var _bras := Vector3.ZERO
var _tete := Vector3.ZERO
var _pret := false
var _rendu := Transform3D()
var _mene := false              # un combat de film (joue/) dit lui-même quand tourner


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 900
	RenderingServer.render_loop_enabled = false
	_garde = Garde.new()
	get_tree().root.add_child.call_deferred(_garde)
	RenderingServer.frame_pre_draw.connect(_tourner_l_image)
	print("FILM debut 0")


## Pour joue/ : on tourne, jusqu'à finir(). Plus aucun moment n'est choisi tout seul, et la vue est celle du jeu.
func tourner(raison: String) -> void:
	_mene = true
	_filme = true
	print("MOMENT debut %d %s" % [Engine.get_process_frames(), raison])


## Rien à voir pour l'instant : on ne dessine plus, jusqu'au prochain tourner().
func couper() -> void:
	_filme = false
	print("MOMENT fin %d" % Engine.get_process_frames())


## Un passage choisi après coup, en images du film : avec un seul « GARDER », le montage ne regarde plus les moments.
func garder(de: int, a: int, raison: String) -> void:
	print("GARDER %d %d %s" % [de, a, raison])


## La dernière image, puis le film s'arrête là.
func finir() -> void:
	if _filme:
		print("MOMENT fin %d" % Engine.get_process_frames())
	_filme = false
	await get_tree().create_timer(0.3).timeout
	get_tree().quit()


func _seconde() -> float:
	return _n / 60.0


func _moment(raison: String) -> void:
	if _mene:
		if raison in ["mort", "fin", "danger"]:
			print("MOMENT note %d %s" % [Engine.get_process_frames(), raison])
		return
	_jusque = maxf(_jusque, _seconde() + float(APRES[raison]))
	if not _filme and _dessinees < AU_PLUS_S * 60.0:
		_filme = true
		print("MOMENT debut %d %s" % [Engine.get_process_frames(), raison])
	elif raison in ["mort", "fin", "danger"]:
		print("MOMENT note %d %s" % [Engine.get_process_frames(), raison])


func _process(delta: float) -> void:
	_n += 1
	_regarder()
	if not _mene and _filme and (_seconde() > _jusque or _dessinees >= AU_PLUS_S * 60.0):
		_filme = false
		print("MOMENT fin %d" % Engine.get_process_frames())
	if _filme:
		_dessinees += 1
		if not _mene:
			_adoucir(delta)
		_montrer_le_titre(delta)
	if is_instance_valid(_garde):
		_garde.filme = _filme
	RenderingServer.render_loop_enabled = _filme and _n % 2 == 0


func _ecouter_la_fin() -> void:
	var histoire := get_node_or_null("/root/Histoire")
	if _ecoute or histoire == null or histoire.get("deroulement") == null:
		return
	_ecoute = true
	histoire.deroulement.quete_finie.connect(func(fiche: Dictionary) -> void:
		print("QUETE FINIE %d %s" % [Engine.get_process_frames(), fiche["titre"]])
		_moment("fin"))


func _regarder() -> void:
	_ecouter_la_fin()
	var etape: String = str(pilote._cle_en_cours)
	if etape != _etape:
		_etape = etape
		print("ETAPE %d %s" % [Engine.get_process_frames(), etape])
		if etape != "":
			_moment("etape")
	var heros := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if heros == null:
		return
	# Nos mots à nous : le nom de travail de la carte et le bouton des essais.
	if _n % 30 == 1 and pilote.current_scene != null:
		for chemin: String in ["Minimap/ZoneMinimap/NomCarte", "Minimap/ZoneMinimap/BoutonEssais"]:
			var n: Node = pilote.current_scene.get_node_or_null(chemin)
			if n != null:
				n.modulate.a = 0.0
	var personnage = get_node("/root/Joueur").personnage
	var pv: int = personnage.obtenir_pv()
	var plein: int = personnage.obtenir_pv_max()
	if _pv > 0 and pv < _pv:
		print("COUP %d recu %d%% reste %d%%" % [Engine.get_process_frames(), roundi(100.0 * (_pv - pv) / plein), roundi(100.0 * pv / plein)])
		_moment("danger" if pv < plein * 0.35 else "combat")
	_pv = pv
	if not personnage.est_vivant():
		if not _mort:
			_mort = true
			_moment("mort")
	else:
		_mort = false
	if _n % 6 != 0:
		return
	# Un ennemi tout près qui perd de la vie : le héros se bat.
	for groupe: String in ["ennemis", "boss"]:
		for e: Node in get_tree().get_nodes_in_group(groupe):
			if not e is Node3D or e.global_position.distance_to(heros.global_position) > PRES * (2.0 if groupe == "boss" else 1.0):
				continue
			var p: Variant = e.get("personnage")
			if p == null or not p.has_method("obtenir_pv"):
				continue
			var vie: int = p.obtenir_pv()
			var cle := e.get_instance_id()
			if _pv_ennemis.has(cle) and vie < _pv_ennemis[cle]:
				_moment("combat")
				if vie <= 0:
					print("TUE %d %s" % [Engine.get_process_frames(), e.name])
			_pv_ennemis[cle] = vie


# --- La vue ---------------------------------------------------------------------------

func _adoucir(delta: float) -> void:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var camera := get_viewport().get_camera_3d()
	_pret = heros != null and camera != null and heros.is_ancestor_of(camera)
	if not _pret:
		_tete = Vector3.ZERO
		return
	var vraie := camera.get_global_transform_interpolated()
	var tete: Vector3 = heros.get_global_transform_interpolated().origin + Vector3.UP * 1.65
	var q := vraie.basis.get_rotation_quaternion()
	var bras := q.inverse() * (vraie.origin - tete)
	if _tete == Vector3.ZERO or _tete.distance_to(tete) > 5.0:  # emmené ailleurs : on coupe
		_sens = q
		_bras = bras
	else:
		var ecart := _sens.angle_to(q)
		if ecart > 0.0005:
			_sens = _sens.slerp(q, clampf(minf(ecart * 5.0, TOURNE) * delta / ecart, 0.0, 1.0))
		_bras = _bras.lerp(bras, 1.0 - exp(-9.0 * delta))
	_tete = tete
	var oeil := _sens * _bras
	var rayon := PhysicsRayQueryParameters3D.create(tete, tete + oeil, 1)
	var mur := (heros as Node3D).get_world_3d().direct_space_state.intersect_ray(rayon)
	if not mur.is_empty():
		oeil = oeil.normalized() * maxf(tete.distance_to(mur.position) - 0.3, 0.6)
	_rendu = Transform3D(Basis(_sens), tete + oeil)


func _tourner_l_image() -> void:
	var camera := get_viewport().get_camera_3d()
	if _pret and _filme and not _mene and camera != null:
		RenderingServer.camera_set_transform(camera.get_camera_rid(), _rendu)


# --- Le titre ---------------------------------------------------------------------------

func _montrer_le_titre(delta: float) -> void:
	if _titre_s <= 0.0:
		return
	if _titre == null:
		var texte := ""
		for mot in OS.get_cmdline_user_args():
			if mot.begins_with("titre="):
				texte = mot.trim_prefix("titre=").replace("_", " ")
		_titre = CanvasLayer.new()
		_titre.layer = 125
		var ligne := Label.new()
		ligne.text = texte
		ligne.add_theme_font_override("font", POLICE)
		ligne.add_theme_font_size_override("font_size", 38)
		ligne.add_theme_color_override("font_color", Color(0.95, 0.9, 0.78))
		ligne.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		ligne.add_theme_constant_override("outline_size", 10)
		ligne.set_anchors_preset(Control.PRESET_CENTER_TOP)
		ligne.grow_horizontal = Control.GROW_DIRECTION_BOTH
		ligne.position.y = 150.0
		ligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_titre.add_child(ligne)
		get_tree().root.add_child(_titre)
	_titre_s -= delta
	(_titre.get_child(0) as Label).modulate.a = clampf(minf(3.6 - _titre_s, _titre_s) * 2.0, 0.0, 1.0)
	if _titre_s <= 0.0:
		_titre.queue_free()


func _exit_tree() -> void:
	print("FILM fin %d" % Engine.get_process_frames())
	if is_instance_valid(_garde):
		_garde.dire_les_sons()
		print("GARDE BILAN %d" % _garde.bilan)
