extends SceneTree
## =============================================================================
## test_champ_des_morts.gd — Les champs des morts : un vieux champ de bataille, des morts sous terre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_champ_des_morts.gd
## Sur la vraie carte d'essai : les deux champs posés, sans tente, feu ni caisse ; le sentier de
## l'ouest libre ; leurs squelettes couchés sous terre (ni visés, ni bougeant), qui se relèvent
## quand le héros approche, chacun au journal, puis debout comme avant. Ailleurs, éteint.

const Cartes := preload("res://scripts/cartes.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const SYSTEME := "lieu_champs_des_morts"
const CAMP := ["tente", "feu", "caisse", "banniere", "foyer"]

var _echecs := 0
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _a_vu(motif: String) -> bool:
	var re := RegEx.create_from_string(motif)
	return _journal.any(func(t: String) -> bool: return re.search(t) != null)


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("/root/Debug").ligne_notee.connect(func(t: String) -> void: _journal.append(t))
	for reglages: String in ["", "essai+jeanzantest"]:
		Catalogue.choisir_reglages(reglages)
		_verifier(not Catalogue.systeme_actif(SYSTEME), "réglages « %s » : éteint" % reglages)
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	_verifier(not Catalogue.systeme_actif(SYSTEME), "au grand siège : éteint")
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.systeme_actif(SYSTEME), "carte d'essai : allumé")
	for nom: String in ["vagues", "horloge_du_monde"]:
		Catalogue.forcer_systeme(nom, false)
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	for i in 90:
		await physics_frame
	var ids: Array = ["champ_des_morts"] + Lieu.lire("champ_des_morts")["autres"]
	for id: String in ids:
		var champ: Node3D = Lieu.trouver(self, id)
		_verifier(champ != null, "%s est sur la carte d'essai" % id)
		if champ != null:
			_le_decor(champ)
	var grand: Node3D = Lieu.trouver(self, "champ_des_morts")
	if grand != null:
		_le_sentier(grand)
		await _les_morts(grand)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _le_decor(champ: Node3D) -> void:
	var pieces: Array = champ.decor.pieces
	_verifier(pieces.size() == champ.fiche["pieces"].size(), "%s : %d pièces posées" % [champ.id, pieces.size()])
	_verifier(champ.decor.get_children().filter(func(n: Node) -> bool: return n.is_in_group(&"tombes_ouvertes")).size() == champ.fiche["tombes"].size(), "%s : %d tombes ouvertes" % [champ.id, champ.fiche["tombes"].size()])
	var de_camp := pieces.filter(func(p: Node3D) -> bool: return CAMP.any(func(c: String) -> bool: return String(p.name).to_lower().contains(c)))
	_verifier(de_camp.is_empty() and champ.fiche["modeles"].keys().all(func(m: String) -> bool: return not CAMP.any(func(c: String) -> bool: return m.contains(c))),
		"%s : ni tente, ni feu, ni caisse, ni bannière" % champ.id)
	var rouillees := pieces.filter(func(p: Node3D) -> bool:
		return p.find_children("*", "MeshInstance3D", true, false).any(func(m: MeshInstance3D) -> bool: return m.get_surface_override_material(0) != null))
	var armes: int = champ.fiche["pieces"].filter(func(p: Dictionary) -> bool: return p["modele"] in champ.fiche["usees"]).size()
	_verifier(rouillees.size() == armes, "%s : %d armes et boucliers rouillés sur %d" % [champ.id, rouillees.size(), armes])
	_verifier(_a_vu("\\[lieu\\] %s : posé en" % champ.id), "%s : posé, au journal" % champ.id)


# Le sentier de l'ouest passe au bord du grand champ : rien du champ ne le barre.
func _le_sentier(champ: Node3D) -> void:
	var routes: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/marche_vers_le_nord.json")) as Dictionary)["routes"]
	var sentier: Array = routes.filter(func(r: Dictionary) -> bool: return str(r["nom"]).contains("ouest"))[0]["points"]
	var espace := champ.get_world_3d().direct_space_state
	var boule := PhysicsShapeQueryParameters3D.new()
	boule.shape = SphereShape3D.new()
	boule.shape.radius = 0.5
	var barres := []
	var vus := 0
	for i in sentier.size() - 1:
		var a := Vector2(sentier[i][0], sentier[i][1])
		var b := Vector2(sentier[i + 1][0], sentier[i + 1][1])
		for k in int(a.distance_to(b)):
			var p := a.lerp(b, k / a.distance_to(b))
			if p.distance_to(Vector2(champ.global_position.x, champ.global_position.z)) > float(champ.fiche["rayon_m"]) + 6.0:
				continue
			vus += 1
			var y: Variant = champ.sol(Vector3(p.x, 0.0, p.y))
			boule.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, (0.0 if y == null else float(y)) + 1.0, p.y))
			if espace.intersect_shape(boule, 8).any(func(t: Dictionary) -> bool: return champ.is_ancestor_of(t["collider"])):
				barres.append(p.round())
	_verifier(vus > 10 and barres.is_empty(), "le sentier de l'ouest est libre (%d pas regardés, barré en %s)" % [vus, barres])


func _les_morts(champ: Node3D) -> void:
	var heros: CharacterBody3D = get_first_node_in_group("joueur")
	heros.get_node("CombatJoueur").intouchable = true
	# Assez près pour que la bulle les fasse venir, trop loin pour qu'ils se lèvent.
	OutilsJoueur.poser(heros, Transform3D(Basis.IDENTITY, champ.to_global(Vector3(0.0, 2.0, 60.0))))
	for i in 120:
		await physics_frame
	var les_siens := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e.get_meta(&"champ_des_morts", "") == champ.id)
	_verifier(les_siens.size() >= 2, "%d morts dans le grand champ : %s" % [les_siens.size(), les_siens.map(func(e: Node) -> String: return e.name)])
	_verifier(les_siens.all(func(e: Node3D) -> bool: return Coulisses.y_est(e) and not e.is_physics_processing() and e.modele_racine.position.y < -1.0),
		"tous sous terre : ni visés, ni bougeant")
	_verifier(_a_vu("couché sous terre en"), "chaque mort couché, au journal")
	if les_siens.is_empty():
		return
	var premier: Node3D = les_siens[0]
	OutilsJoueur.poser(heros, Transform3D(Basis.IDENTITY, premier.global_position + Vector3(0.0, 2.0, 7.0)))
	for i in 20:
		await physics_frame
	_verifier(_a_vu("%s \\(.*\\) se relève du sol en .* : le héros à" % premier.name), "%s se relève, au journal : où et pourquoi" % premier.name)
	_verifier(premier.modele_racine.position.y < -0.05, "on le voit sortir du sol (%.2f m)" % premier.modele_racine.position.y)
	for i in 150:
		await physics_frame
	_verifier(is_instance_valid(premier) and not Coulisses.y_est(premier) and premier.is_physics_processing() and absf(premier.modele_racine.position.y) < 0.01,
		"debout : il peut être visé et se bat")
	_verifier(_a_vu("%s \\(.*\\) debout en" % premier.name), "debout, au journal")
