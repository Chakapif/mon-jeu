extends SceneTree
## =============================================================================
## test_plus_de_cartoon.gd — Plus aucun ancien modèle ni ancienne image à l'écran
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_plus_de_cartoon.gd
## Ouvre la carte d'essai et le grand siège, y fait venir chaque ennemi, tenir chaque arme, poser
## chaque objet par terre et ouvrir le sac, puis regarde d'où vient ce qui s'affiche.
## La carte de jeu et Jeanzantest gardent leurs modèles : elles ne sont pas regardées ici.

const Anciens := preload("res://scripts/anciens_affiches.gd")
const Realistes := preload("res://scripts/gardiens_realistes.gd")
const ObjetAuSol := preload("res://scripts/objet_au_sol.gd")
const CARTES := {"essai": "res://scenes/essai.tscn", "grand siège": "res://scenes/mondes/grand_siege.tscn"}
const DALLE := Vector3(30, 0.1, 0)

## Déjà choisis tels quels : le cristal des tours du dôme, sous sa nouvelle matière.
const GARDES := ["res://assets/quaternius/cristal/cristal.glb", "res://assets/quaternius/cristal/cristal_Atlas.png"]

## Ce qui n'est pas encore remplacé : le fichier, puis le chantier qui s'en occupe. Une ligne
## qui ne sert plus rend le test rouge : cette liste ne peut que raccourcir.
const EXCEPTIONS := {}

var _echecs := 0
var _servies := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	for nom: String in CARTES:
		print("-- %s --" % nom)
		Catalogue.choisir_reglages("essai")
		change_scene_to_file(CARTES[nom])
		for i in 3600:
			await process_frame
			if i > 5 and current_scene != null and current_scene.scene_file_path == CARTES[nom] and current_scene.is_node_ready():
				break
		await _images(120)
		_verifier(current_scene != null and current_scene.scene_file_path == CARTES[nom], "la carte est ouverte")
		root.get_node("Joueur").personnage.invulnerable = true
		root.get_node("Joueur").personnage.definir_niveau(60)
		for objet: Dictionary in Catalogue.lister_objets():
			root.get_node("Joueur").inventaire.ajouter(objet["id"], 2)
		_juger(Anciens.chercher(root), nom)
		await _tenir_les_armes(nom)
		await _ouvrir_le_sac(nom)
		if nom == "essai":
			await _poser_les_objets(nom)
			await _faire_venir_les_ennemis(nom)
			await _faire_venir_les_mercenaires(nom)
	_verifier(not "/kaykit/" in FileAccess.get_file_as_string("res://scenes/tour_du_dome.tscn"),
		"les tours du dôme n'ont plus aucune pièce ancienne dans leur scène, torches comprises")
	for chemin: String in EXCEPTIONS:
		_verifier(_servies.has(chemin), "encore à remplacer (%s) : %s" % [EXCEPTIONS[chemin], chemin])
	print("=== %d échec(s), %d exception(s) ===" % [_echecs, EXCEPTIONS.size()])
	quit(1 if _echecs > 0 else 0)


func _tenir_les_armes(carte: String) -> void:
	var joueur := root.get_node("Joueur")
	var trouves := {}
	var tenues := 0
	for objet: Dictionary in Catalogue.lister_objets():
		if objet["emplacement"] in ["arme", "bouclier"]:
			joueur.equiper(objet["emplacement"], objet["id"])
			await _images(10)
			tenues += int(joueur.personnage.equipement.obtenir(objet["emplacement"]) == objet["id"])
			trouves.merge(Anciens.chercher(current_scene.get_node("Player")))
	_verifier(tenues >= 10, "%s : %d armes et boucliers tenus" % [carte, tenues])
	_juger(trouves, carte + ", armes en main")


func _ouvrir_le_sac(carte: String) -> void:
	var hud := current_scene.get_node("Hud")
	for nom: String in ["panneau_sac", "panneau_profil", "panneau_journal", "panneau_talents"]:
		hud._basculer_panneau(hud.get(nom))
		await _images(6)
		_juger(Anciens.chercher(root), "%s, %s" % [carte, nom])
		hud._basculer_panneau(hud.get(nom))
	paused = false


func _poser_les_objets(carte: String) -> void:
	var trouves := {}
	for objet: Dictionary in Catalogue.lister_objets():
		var pose: Node3D = ObjetAuSol.new({"cle": objet["id"], "quantite": 1}, {"nom": "", "couleur": "ffffff",
			"icone": objet["icone"]})
		pose.position = DALLE + Vector3(0, 0, 8)
		current_scene.add_child(pose)
		await _images(3)
		if is_instance_valid(pose):
			trouves.merge(Anciens.chercher(pose))
			pose.queue_free()
	_juger(trouves, carte + ", objets par terre")


# Les quatre anciens gardiens ne viennent plus : les créatures réalistes ont pris leurs combats.
func _faire_venir_les_ennemis(carte: String) -> void:
	current_scene.get_node("Player").global_position = DALLE
	var partis := []
	for id: String in ["gardien_tisseuse", "gardien_fleau", "gardien_cerf", "gardien_brute", "gardien_passeur", "gardien_ossuaire"]:
		partis.append(Realistes.entree(id)["comme"])
	var trouves := {}
	for fiche: Dictionary in Catalogue.lister_pnjs():
		# Le mannequin est posé par sa scène, déjà regardée ; le fantôme ne vient pas sans un héros mort.
		if fiche["id"] in partis or fiche["id"] in ["mannequin", "fantome_heros"]:
			continue
		var butin: String = fiche.get("voleur", {}).get("sac", "")  # ne se voit qu'après un vol
		if Anciens.ancien(butin):
			trouves[butin] = fiche["id"]
		var corps: Node = load("res://scripts/apparition.gd").creer(fiche["id"])
		if corps == null:
			continue
		corps.set_meta("poste_bulle", true)
		corps.position = DALLE + Vector3(0, 0.3, 6)
		current_scene.add_child(corps)
		await _images(6)
		if is_instance_valid(corps):
			for chemin: String in Anciens.chercher(corps):
				trouves[chemin] = fiche["id"]
			corps.queue_free()
		await _images(2)
	_juger(trouves, carte + ", ennemis et habitants")


# Les mercenaires du siège et leur recruteur ne sont là qu'une fois le siège commencé et le
# groupe payé : /siege mercenaires fait les deux.
func _faire_venir_les_mercenaires(carte: String) -> void:
	var siege := current_scene.get_tree().get_first_node_in_group(&"siege_deux_temps")
	if siege == null:
		return
	siege.commande(PackedStringArray(["mercenaires"]))
	await _images(30)
	_verifier(siege.compagnie.debout().size() == 5, "%s : cinq mercenaires et leur recruteur" % carte)
	_juger(Anciens.chercher(siege), carte + ", mercenaires du siège")


func _juger(trouves: Dictionary, ou: String) -> void:
	var refuses := []
	for chemin: String in trouves:
		if chemin in GARDES:
			continue
		if EXCEPTIONS.has(chemin):
			_servies[chemin] = true
		else:
			refuses.append("%s (%s)" % [chemin, trouves[chemin]])
	refuses.sort()
	_verifier(refuses.is_empty(), "%s : rien d'ancien à l'écran%s" % [ou, "" if refuses.is_empty() else "\n          " + "\n          ".join(refuses)])


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	_echecs += int(not ok)


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame
