extends SceneTree
## Tout son se lit au journal : une ligne par seconde où quelque chose a sonné (nom, nombre,
## script qui l'a demandé), le début et la fin de chaque boucle. Puis le cas entendu dans la
## cour de Garm : la cible meurt pendant une pluie de flèches, et deux secondes après la fin
## de la pluie, plus rien ne sonne de lui-même.
##   godot --headless --audio-driver Dummy --path . -s res://scripts/test_sons_au_journal.gd

const Cartes := preload("res://scripts/cartes.gd")
const ENNEMI := preload("res://scenes/ennemi.tscn")
const PLAINE := Vector3(-110.0, 0.2, 60.0)
## Ce qui sonne sans que le héros fasse rien : l'ambiance et la musique, rien d'autre.
const PERMIS := ["pas", "pas_ennemi", "ennemi_pas"]
## Les boucles accrochées au décor, qui ne s'arrêtent jamais.
const DECOR := ["cascade_boucle"]

var _echecs := 0
var _lignes: Array[String] = []
var _sons: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print(("[OK] " if ok else "[ECHEC] ") + texte)
	if not ok:
		_echecs += 1


func _temps(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await physics_frame


func _lancer() -> void:
	_sons = root.get_node("Sons")
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	await _seconde_et_boucles()
	await _pluie_sur_une_cible_qui_meurt()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _seconde_et_boucles() -> void:
	print("\n-- Le journal des sons --")
	_lignes.clear()
	for i in 3:
		_sons._dernier.clear()
		_sons.jouer("impact")
	await _temps(1.2)
	var seconde := _lignes.filter(func(l: String) -> bool: return l.begins_with("[sons] joués en 1 s :"))
	_verifier(seconde.any(func(l: String) -> bool: return "impact ×3 (test_sons_au_journal.gd:" in l),
		"une ligne par seconde : nom, nombre, qui le demande %s" % [seconde])
	var porteur := Node3D.new()
	porteur.name = "Porteur"
	root.add_child(porteur)
	_sons.attacher("boule_de_feu_vol", porteur)
	porteur.queue_free()
	await process_frame
	await process_frame
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[sons] boucle boule_de_feu_vol : commence, sur Porteur (test_sons_au_journal.gd:")),
		"une boucle qui commence, sur quoi, et qui l'a lancée")
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[sons] boucle boule_de_feu_vol : finie, sur Porteur")),
		"et sa fin")
	_lignes.clear()
	_sons.regler_boucle("musique_combat", 0.0)
	_lignes.clear()
	_sons.regler_boucle("musique_combat", 1.0)
	_sons.regler_boucle("musique_combat", 1.0)
	_sons.regler_boucle("musique_combat", 0.0)
	_verifier(_lignes.filter(func(l: String) -> bool: return l.begins_with("[sons] boucle musique_combat :")).size() == 2,
		"une boucle réglée : une ligne quand elle commence, une quand elle se tait %s" % [_lignes])


func _pluie_sur_une_cible_qui_meurt() -> void:
	print("\n-- Cible tuée pendant une pluie de flèches --")
	var joueur := root.get_node("Joueur")
	var scene: String = Cartes.CARTES["jeanzantest"]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _temps(1.0)
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.free()
	var heros: CharacterBody3D = current_scene.get_node("Player")
	var combat: Node = heros.get_node("CombatJoueur")
	for quoi: Array in [["torse", "cape_elfe"], ["arme", "arc"]]:
		joueur.inventaire.ajouter(quoi[1])
		joueur.equiper(quoi[0], quoi[1])
	heros.global_position = PLAINE
	heros.velocity = Vector3.ZERO
	heros.cap = 0.0
	heros.get_node("CameraPivot").rotation.y = PI
	await _temps(0.5)
	var cible: CharacterBody3D = ENNEMI.instantiate()
	cible.id_pnj = "squelette_guerrier"
	current_scene.add_child(cible)
	cible.deplacer_poste(heros.global_position + Vector3(0.0, 0.0, 9.0))
	cible.reapparition = 0.0
	cible.pv_max = 60
	cible.personnage.definir_pv_max(60)
	cible.personnage.definir_pv(60)
	cible.distance_detection = 0.0
	cible.vitesse = 0.0
	cible.portee_attaque = 0.0
	await physics_frame
	heros.get_node("Ciblage").choisir(cible)
	var automatique: Node = combat.get_node_or_null("CoupAutomatique")
	if automatique != null:
		automatique.engagee = true
	combat.pouvoirs.remplir_la_jauge()
	_verifier(combat.lancer("pluie_fleches"), "la pluie de flèches part")
	await _temps(1.5)
	_verifier(not cible.est_vivant(), "la cible meurt sous la pluie")
	for i in 600:
		if combat.pouvoirs.ultime_en_cours() == "":
			break
		await physics_frame
	_verifier(combat.pouvoirs.ultime_en_cours() == "", "la pluie finit")
	await _temps(0.5)
	_sons._cette_seconde.clear()
	_lignes.clear()
	await _temps(2.0)
	var joues := _lignes.filter(func(l: String) -> bool: return l.begins_with("[sons] joués en 1 s :"))
	var noms := RegEx.create_from_string("(\\w+) ×\\d+")
	var de_trop := joues.filter(func(l: String) -> bool:
		return noms.search_all(l).any(func(m: RegExMatch) -> bool: return m.get_string(1) not in PERMIS))
	_verifier(de_trop.is_empty(), "deux secondes après : rien ne sonne de lui-même %s" % [de_trop])
	# Les cascades du décor chantent toujours : seules les boucles d'une attaque ou d'un tir comptent.
	var attaches: Array = get_nodes_in_group(_sons.ATTACHES).filter(func(n: Node) -> bool:
		return n.playing and str(n.get_meta("evenement")) not in DECOR)
	_verifier(attaches.is_empty(), "aucune boucle accrochée ne tourne encore %s" % [attaches.map(func(n: Node) -> String: return str(n.get_meta("evenement")))])
