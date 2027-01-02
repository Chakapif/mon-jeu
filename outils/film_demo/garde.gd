extends Node
## =============================================================================
## garde.gd — Ce que la vidéo de démonstration ne doit jamais montrer
## =============================================================================
## Regarde l'écran quatre fois par seconde pendant le film, et écrit une ligne par défaut :
##   GARDE | seconde du film | règle | ce qui a été vu
## À la fin : « GARDE BILAN n ». Zéro, sinon la vidéo ne se publie pas. Les défauts de caméra
## ne comptent pas dans ce nombre : controler.py donne leurs secondes, à regarder une par une.
## Règles : textes (interdits.json), fenêtres d'essai, sons écartés, caméra collée ou qui
## saute. Le reste se regarde à l'œil : voir LISEZMOI.md.

const DECOR := 1              # le calque du terrain et des murs (scripts/calques.gd)
const TOUTES_LES := 8         # images
const COLLEE_M := 1.1         # la caméra plus près du héros que cela…
const COLLEE_S := 1.0         # … aussi longtemps : collée au mur
const CACHE_S := 0.7          # le héros caché par un mur, ou la caméra dedans
const SAUT_RAD := 0.35        # la vue tournée d'autant en une image : un à-coup
const SAUT_M := 3.0

var filme := false            # hors des passages gardés, rien ne compte
var seconde := 0.0
var _bras_avant := -1.0        # pour dire d'où vient un saut de la vue : le bras de la caméra, ou la main du pilote
var bilan := 0
var camera_a_voir := 0

var _textes: Array[RegEx] = []
var _fenetres: Array = []
var _noeuds: Array = []
var _voix := ""
var _vus := {}
var _n := 0
var _lecteurs: Array = []
var _copies := {}
var sons := {}                # fichier -> images où il a joué
var _collee := 0.0
var _cache := 0.0
var _avant := Transform3D()
var _camera_avant: Camera3D


## Les fichiers de données que les règles locales remplacent, avant d'ouvrir la carte.
static func preparer() -> void:
	var prives := "res://outils/film_demo/interdits_prives.json"
	if not FileAccess.file_exists(prives):
		return
	var a_poser: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(prives)).get("poser", {})
	for vers: String in a_poser:
		DirAccess.make_dir_recursive_absolute(vers.get_base_dir())
		DirAccess.copy_absolute(a_poser[vers], vers)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	var regles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://outils/film_demo/interdits.json"))
	# Un second fichier, facultatif et jamais dans le dépôt, avec les mêmes rubriques.
	var en_plus = JSON.parse_string(FileAccess.get_file_as_string("res://outils/film_demo/interdits_prives.json")) \
		if FileAccess.file_exists("res://outils/film_demo/interdits_prives.json") else {}
	print("GARDE : règles privées %s" % ("lues" if not en_plus.is_empty() else "ABSENTES"))
	for motif: String in regles["textes"] + en_plus.get("textes", []):
		_textes.append(RegEx.create_from_string("(?i)" + motif))
	_fenetres = regles["fenetres"] + en_plus.get("fenetres", [])
	_noeuds = en_plus.get("noeuds", [])
	_voix = en_plus.get("son_ecarte", "")
	get_tree().node_added.connect(_noter_un_lecteur)
	for genre: String in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]:
		for l: Node in get_tree().root.find_children("*", genre, true, false):
			_noter_un_lecteur(l)


func _noter_un_lecteur(n: Node) -> void:
	if (n is AudioStreamPlayer or n is AudioStreamPlayer2D or n is AudioStreamPlayer3D) and not n in _lecteurs:
		_lecteurs.append(n)


## Tout ce qui joue pendant le film, à chaque image : la liste des sons joués, avec leurs auteurs à citer.
func _relever_les_sons() -> void:
	_lecteurs = _lecteurs.filter(func(l: Variant) -> bool: return is_instance_valid(l))
	for l: Variant in _lecteurs:
		if l.playing and l.stream != null:
			for f in _fichiers(l.stream, l):
				sons[f] = int(sons.get(f, 0)) + 1


func _fichiers(flux: AudioStream, l: Node) -> PackedStringArray:
	if flux is AudioStreamRandomizer:
		var tous: PackedStringArray = []
		for i in flux.streams_count:
			if flux.get_stream(i) != null:
				tous.append_array(_fichiers(flux.get_stream(i), l))
		return tous
	if flux.resource_path != "":
		return [flux.resource_path]
	# Une copie faite par le jeu n'a plus de nom : on la garde, _retrouver() la compare aux fichiers.
	var nom := "sans fichier : %s, %s" % [flux.get_class(), l.get_path()]
	_copies[nom] = flux
	return [nom]


## Le fichier dont [param flux] est la copie, octet pour octet ; "" si aucun.
func _retrouver(flux: AudioStream) -> String:
	for dossier: String in ["res://assets/sons", "res://assets/musiques", "res://assets/voix"]:
		for chemin: String in _tous_les_sons(dossier):
			var autre := load(chemin) as AudioStream
			if autre == null or autre.get_class() != flux.get_class() or not is_equal_approx(autre.get_length(), flux.get_length()):
				continue
			if flux is AudioStreamOggVorbis:
				if autre.packet_sequence != null and flux.packet_sequence != null \
						and hash(autre.packet_sequence.packet_data) == hash(flux.packet_sequence.packet_data):
					return chemin
			elif autre.data == flux.data:
				return chemin
	return ""


func _tous_les_sons(dossier: String) -> PackedStringArray:
	var tous: PackedStringArray = []
	for f: String in DirAccess.get_files_at(dossier):
		if f.get_extension() in ["ogg", "mp3", "wav"]:
			tous.append(dossier.path_join(f))
	for d: String in DirAccess.get_directories_at(dossier):
		tous.append_array(_tous_les_sons(dossier.path_join(d)))
	return tous


## Une ligne par son joué, à la fin.
func dire_les_sons() -> void:
	for nom: String in _copies:
		var vrai := _retrouver(_copies[nom])
		if vrai != "":
			sons[vrai] = maxi(int(sons.get(vrai, 0)), int(sons[nom]))
			sons.erase(nom)
	var noms := sons.keys()
	noms.sort()
	for f: String in noms:
		print("SON | %s | %d images" % [f, sons[f]])
	print("SON BILAN %d" % noms.size())


func _process(delta: float) -> void:
	if not filme:
		_camera_avant = null
		_collee = 0.0
		_cache = 0.0
		return
	seconde += delta
	_n += 1
	_regarder_la_camera(delta)
	_relever_les_sons()
	if _n % TOUTES_LES == 0:
		_parcourir(get_tree().root)


func _signaler(regle: String, vu: String) -> void:
	var cle := regle + vu
	if _vus.has(cle) and seconde - float(_vus[cle]) < 5.0:
		_vus[cle] = seconde
		return
	_vus[cle] = seconde
	if regle == "caméra":
		camera_a_voir += 1  # à regarder à cette seconde ; ne refuse pas la vidéo à lui seul
	else:
		bilan += 1
	print("GARDE | %.1f | %s | %s" % [seconde, regle, vu.left(160).replace("\n", " ")])


func _parcourir(n: Node) -> void:
	if n is CanvasLayer and not n.visible or n is CanvasItem and not n.visible or n is Node3D and not n.visible:
		if not n is Node3D:
			return
	var script: Script = n.get_script()
	if script != null:
		var chemin := script.resource_path
		for f: String in _fenetres:
			if chemin.ends_with(f) and _se_voit(n):
				_signaler("fenêtre d'essai", chemin.get_file())
		for f: String in _noeuds:
			if chemin.contains(f) and _se_voit(n):
				_signaler("à ne pas montrer", str(n.name))
	if n is Label or n is RichTextLabel or n is Button or n is LineEdit or n is Label3D:
		var texte: String = n.get_parsed_text() if n is RichTextLabel else n.text
		if texte != "" and _se_voit(n):
			for r in _textes:
				var m := r.search(texte)
				if m != null:
					_signaler("texte", "« %s » dans « %s »" % [m.get_string(), texte])
	elif (n is AudioStreamPlayer or n is AudioStreamPlayer3D) and n.playing and n.stream != null:
		if _voix != "" and n.stream.resource_path.contains(_voix):
			_signaler("son", n.stream.resource_path.get_file())
	for enfant in n.get_children():
		_parcourir(enfant)


func _se_voit(n: Node) -> bool:
	if n is Control:
		return n.is_visible_in_tree() and _opaque(n) \
			and n.get_global_rect().intersects(n.get_viewport().get_visible_rect()) and n.size.x > 1.0
	if n is Node3D:
		var camera := n.get_viewport().get_camera_3d()
		return (n is VisualInstance3D or n.find_children("*", "VisualInstance3D", true, false).any(func(v: Node3D) -> bool: return v.is_visible_in_tree())) \
			and n.is_visible_in_tree() and camera != null and camera.is_position_in_frustum(n.global_position) \
			and camera.global_position.distance_to(n.global_position) < 250.0
	if n is CanvasLayer:
		# Une fenêtre fermée garde son calque : elle compte si un de ses cadres se voit.
		return n.visible and n.find_children("*", "Control", true, false).any(
			func(c: Control) -> bool: return (c is Label or c is Button or c is Panel or c is PanelContainer) and _se_voit(c))
	return false


func _opaque(c: Node) -> bool:
	while c is CanvasItem:
		if c.modulate.a < 0.05 or c.self_modulate.a < 0.05:
			return false
		c = c.get_parent()
	return true


func _heros_ici() -> String:
	var heros := get_tree().current_scene.get_node_or_null("Player") as Node3D if get_tree().current_scene != null else null
	return str(heros.global_position.snapped(Vector3.ONE * 0.1)) if heros != null else "?"


func _regarder_la_camera(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var ici := camera.global_transform
	if camera == _camera_avant:
		var tourne := ici.basis.get_rotation_quaternion().angle_to(_avant.basis.get_rotation_quaternion())
		if tourne > SAUT_RAD:
			_signaler("caméra", "tourne de %d° en une image" % roundi(rad_to_deg(tourne)))
		if ici.origin.distance_to(_avant.origin) > SAUT_M:
			_signaler("caméra", "saute de %d m" % roundi(ici.origin.distance_to(_avant.origin)))
			var bras := camera.get_parent() as SpringArm3D
			print("SAUT %d : %.1f m ; bras %.1f m sur %.1f voulus, %.1f avant ; héros %s" % [Engine.get_process_frames(), ici.origin.distance_to(_avant.origin),
				bras.get_hit_length() if bras != null else -1.0, bras.spring_length if bras != null else -1.0, _bras_avant, _heros_ici()])
	_camera_avant = camera
	_avant = ici
	_bras_avant = (camera.get_parent() as SpringArm3D).get_hit_length() if camera.get_parent() is SpringArm3D else -1.0
	var heros := get_tree().current_scene.get_node_or_null("Player") as Node3D if get_tree().current_scene != null else null
	if heros == null:
		return
	if heros is CollisionObject3D:
		var rayon := PhysicsRayQueryParameters3D.create(ici.origin, heros.global_position + Vector3.UP * 1.4, DECOR, [heros.get_rid()])
		rayon.hit_from_inside = true
		_cache = _cache + delta if not heros.get_world_3d().direct_space_state.intersect_ray(rayon).is_empty() else 0.0
		if _cache > CACHE_S:
			_signaler("caméra", "un mur cache le héros, en %s" % heros.global_position.round())
	_collee = _collee + delta if ici.origin.distance_to(heros.global_position + Vector3.UP * 1.4) < COLLEE_M else 0.0
	if _collee > COLLEE_S:
		_signaler("caméra", "collée au héros depuis plus d'une seconde")
