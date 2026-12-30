extends SceneTree
## =============================================================================
## pilotes.gd — Les photos pilotes : chaque étape des quêtes, deux vues, interface comprise
## =============================================================================
##   godot --path . --resolution 1280x720 --fixed-fps 30 -s res://outils/photos/pilotes.gd -- <dossier> <quêtes : 1,2,4> [première quête]
## Ne se lance pas à la main : pilotes.py le fait, par lots, et repart après une quête qui fait tomber Godot.
## Sur la carte d'essai, chaque quête est ouverte par son bouton (« /histoire N »), puis, étape par étape :
##   <qNN-eK>-arrivee.jpg  la caméra du jeu, le héros posé à quelques pas, tourné vers l'endroit de l'étape
##   <qNN-eK>-chose.jpg    une caméra plus près, sur l'endroit lui-même
## et l'étape est passée (comme « /passer ») pour la suivante. Une étape sans endroit, ou sur une autre carte, n'a que
## la vue d'arrivée là où le héros se trouve. Une ligne par vue dans <dossier>/legendes.txt : l'endroit, ce que dit le
## journal (ce qu'on devrait y voir). Marques : « @@PHOTO DEBUT n », « @@PHOTO VUE fichier », « @@PHOTO FIN n code ».

const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Torches := preload("res://scripts/histoire/acte1a/torches.gd")
const VillageVide := preload("res://scripts/histoire/acte1a/village_vide.gd")
const AUPRES := 5.0      # mètres entre le héros et une chose posée par la quête (table, trappe, torche)
const A_COTE := 2.2      # le héros un peu à gauche : la chose est à droite de lui, pas cachée derrière
const CHOSES := 16       # au plus, par sorte de chose
const TAILLE := Vector2i(1280, 720)
const RECUL := 12.0      # mètres entre le héros et l'endroit, à l'arrivée
const PRES := 7.0        # mètres entre la caméra « chose » et l'endroit
const POSEES := 20       # images laissées au monde après avoir posé le héros
const DESSINEES := 3     # images avant chaque photo

var _dossier := "pilotes"
var _histoire: Node
var _heros: CharacterBody3D
var _camera: Camera3D
var _camera_du_jeu: Camera3D
var _legendes: FileAccess
var _vues_choses := {}  # sorte -> déjà photographiée


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var a := OS.get_cmdline_user_args()
	_dossier = a[0]
	var quetes := Array(a[1].split(",")).map(func(x: String) -> int: return int(x))
	var premiere: int = int(a[2]) if a.size() > 2 else int(quetes[0])
	DirAccess.make_dir_recursive_absolute(_dossier)
	_legendes = FileAccess.open(_dossier.path_join("legendes.txt"), FileAccess.READ_WRITE if FileAccess.file_exists(_dossier.path_join("legendes.txt")) else FileAccess.WRITE)
	_legendes.seek_end()
	root.size = TAILLE
	# Le plus rapide : rien n'est dessiné entre deux photos (le monde, lui, avance).
	RenderingServer.render_loop_enabled = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 1800:
		await process_frame
		if current_scene != null and root.get_node_or_null("Histoire") != null:
			break
	await _attendre(1.0)
	_histoire = root.get_node_or_null("Histoire")
	_heros = get_first_node_in_group("joueur") as CharacterBody3D
	if _histoire == null or _heros == null:
		print("@@PHOTO CARTE ECHEC : pas d'histoire ou pas de héros sur la carte d'essai")
		quit(2)
		return
	_camera_du_jeu = root.get_viewport().get_camera_3d()
	var pire := 0
	for n: int in quetes.slice(maxi(quetes.find(premiere), 0)):
		print("@@PHOTO DEBUT %d" % n)
		var code: int = await _quete(n)
		print("@@PHOTO FIN %d %d" % [n, code])
		pire = maxi(pire, code)
	_legendes.close()
	quit(pire)


func _quete(n: int) -> int:
	var dit: String = Commandes.executer("/histoire %d" % n)
	await _attendre(1.5)
	var fiche: Dictionary = _histoire.deroulement.quete_en_cours()
	if fiche.is_empty() or int(fiche.get("numero", -1)) != n:
		printerr("pilotes : la quête %d ne s'ouvre pas (%s)" % [n, dit])
		return 1
	var titre := str(fiche.get("titre", ""))
	var avant := _heros.global_position
	var pire := 0
	for k in fiche["etapes"].size():
		var etape: Dictionary = _histoire.deroulement.etape_en_cours()
		if etape.is_empty() or _histoire.deroulement.quete_en_cours().get("numero", -1) != n:
			break
		var nom := "q%02d-e%d" % [n, k + 1]
		var texte := "quête %d « %s », étape %d « %s » (%s) : %s" % [n, titre, k + 1, etape.get("id", ""), etape.get("type", ""),
			etape.get("journal", "")]
		var lieu: Variant = etape.get("lieu")
		if lieu is Array and lieu.size() == 3 and not etape.has("carte"):
			var cible := Vector3(lieu[0], lieu[1], lieu[2])
			cible.y = _sol(cible.x, cible.z, cible.y)
			pire = maxi(pire, await _deux_vues(nom, texte, avant, cible))
			avant = cible
		else:
			pire = maxi(pire, await _photo(nom + "-arrivee", texte + " — sans endroit sur cette carte : là où est le héros"))
		pire = maxi(pire, await _choses_de_la_quete(nom))
		_histoire.deroulement.finir_etape(str(etape.get("id", "")))
		await _attendre(0.4)
	return pire


func _deux_vues(nom: String, texte: String, de: Vector3, cible: Vector3) -> int:
	var sens := Vector3(cible.x - de.x, 0, cible.z - de.z)
	sens = sens.normalized() if sens.length() > 3.0 else Vector3.FORWARD
	var ici := cible - sens * RECUL
	ici.y = _sol(ici.x, ici.z, cible.y) + 0.2
	OutilsJoueur.poser(_heros, Transform3D(Basis.looking_at(sens, Vector3.UP), ici))
	_jeu()
	for i in POSEES:
		await physics_frame
	var pire := await _photo(nom + "-arrivee", texte + " — ce que voit le joueur en arrivant")
	if _camera == null or not is_instance_valid(_camera):
		_camera = Camera3D.new()
		_camera.far = 900.0
		_camera.fov = 55.0
		current_scene.add_child(_camera)
	var oeil := cible - sens * PRES + Vector3.UP * 3.0
	_camera.look_at_from_position(oeil, cible + Vector3.UP * 0.8, Vector3.UP)
	_camera.current = true
	pire = maxi(pire, await _photo(nom + "-chose", texte + " — l'endroit lui-même"))
	_jeu()
	return pire


## Ce que la quête pose seulement pendant qu'elle se joue : chaque table, porte et la trappe du village
## (quête 3), chaque torche de la nuit (quête 2). Une vue de chaque, le héros à quelques pas, une fois.
func _choses_de_la_quete(nom: String) -> int:
	await _attendre(1.0)  # la nuit et les torches se décident deux fois par seconde
	var pire := 0
	for n: Node in root.find_children("*", "Node3D", true, false):
		if n.get_script() == VillageVide and n.get("_decor_montre") and n.get("_pret") and not _vues_choses.has("village"):
			_vues_choses["village"] = true
			var liste: Array = []
			for i in n.tables.size():
				liste.append(["table-%d" % (i + 1), n.tables[i], "une table mise, les tabourets repoussés"])
			for i in n.portes.size():
				liste.append(["porte-%d" % (i + 1), n.portes[i], "une porte arrachée, griffée de l'intérieur"])
			if n.trappe != null:
				liste.append(["trappe", n.trappe, "le perron de planches et sa trappe (dessous, l'enfant)"])
			pire = maxi(pire, await _vues_de(nom, liste))
		elif n.get_script() == Torches and n.allumees and not _vues_choses.has("torches"):
			_vues_choses["torches"] = true
			await _attendre(3.0)  # les flammes montent
			var liste: Array = []
			for t: Node in n.get_children():
				if t is Node3D and liste.size() < CHOSES:
					liste.append([str(t.name).to_lower(), t, "une torche allumée, la nuit (perche, pot de fer, flamme, sa lumière)"])
			pire = maxi(pire, await _vues_de(nom, liste))
	return pire


func _vues_de(nom: String, liste: Array) -> int:
	var pire := 0
	for une: Array in liste:
		var chose: Node3D = une[1]
		var cible := chose.global_position
		var sens := Vector3(cible.x - _heros.global_position.x, 0, cible.z - _heros.global_position.z)
		sens = sens.normalized() if sens.length() > 1.0 else Vector3.FORWARD
		var ici := cible - sens * AUPRES + sens.cross(Vector3.UP) * -A_COTE
		ici.y = _sol(ici.x, ici.z, cible.y, cible.y + 2.5) + 0.2   # pas depuis le ciel : ni toit, ni rempart
		OutilsJoueur.poser(_heros, Transform3D(Basis.looking_at(sens, Vector3.UP), ici))
		_jeu()
		for i in POSEES:
			await physics_frame
		pire = maxi(pire, await _photo("%s-%s" % [nom, une[0]], "%s, à %d m, vue du joueur : %s" % [une[0], int(AUPRES), une[2]]))
	return pire


func _jeu() -> void:
	if _camera_du_jeu != null and is_instance_valid(_camera_du_jeu):
		_camera_du_jeu.make_current()


func _sol(x: float, z: float, sinon: float, depuis := 80.0) -> float:
	var y: Variant = PlaceDeCombat.terrain(current_scene, Vector3(x, depuis, z))
	return sinon if y == null else float(y)


func _attendre(secondes: float) -> void:
	await create_timer(secondes, true, false, true).timeout


func _photo(nom: String, legende: String) -> int:
	var t0 := Time.get_ticks_msec()
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var e := root.get_texture().get_image().save_jpg(chemin, 0.88)
	RenderingServer.render_loop_enabled = false
	print("@@PHOTO VUE %s (%d ms)" % [chemin, Time.get_ticks_msec() - t0])
	_legendes.store_line("%s.jpg : %s" % [nom, legende])
	_legendes.flush()
	return 0 if e == OK else 1
