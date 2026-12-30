extends SceneTree
## =============================================================================
## test_montrer.gd — /montrer pose des corps à regarder, et rien d'autre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_montrer.gd

const Montrer := preload("res://scripts/montrer.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const ActionsEssai := preload("res://scripts/actions_essai.gd")

var _nb := 0
var _echecs := 0
var _monde: Node3D
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== /montrer ===")
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	_monde = Node3D.new()
	root.add_child(_monde)
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(400.0, 2.0, 400.0)
	sol.add_child(forme)
	sol.position.y = -1.0
	_monde.add_child(sol)
	_heros = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_heros)
	ActionsEssai.declarer(self)
	for i in 10:
		await physics_frame
	_la_liste()
	await _les_dragons()
	await _chacun()
	_les_refus()
	_monde.free()
	await _le_corps_du_combat()
	for carte: String in ["", "jeanzantest"]:
		Catalogue.choisir_reglages(carte)
		_verifier(not Catalogue.systeme_actif("actions_essai"), "carte « %s » : éteinte" % (carte if carte != "" else "jeu"))
	Catalogue.choisir_reglages("")
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _montres() -> Array:
	var rangs := get_nodes_in_group(Montrer.GROUPE)
	return rangs[0].get_children() if not rangs.is_empty() else []


func _la_liste() -> void:
	print("--- la liste")
	var ids := []
	for fiche: Dictionary in Montrer.donnees()["modeles"]:
		ids.append(fiche["id"])
		if fiche.has("pnj"):
			_verifier(not Catalogue.obtenir_pnj(fiche["pnj"]).is_empty(), "%s : le personnage existe" % fiche["id"])
		elif fiche.has("objet"):
			_verifier(not Catalogue.obtenir_objet(fiche["objet"]).is_empty(), "%s : l'objet existe" % fiche["id"])
		elif fiche.has("modeles"):
			_verifier(ResourceLoader.exists(fiche["modeles"][-1]["fichier"]), "%s : son dernier recours existe" % fiche["id"])
	_verifier(ids.all(func(id: String) -> bool: return Montrer.trouver(id)["id"] == id), "chaque nom mène au sien")
	_verifier(Montrer.trouver("Sauron")["id"] == "sorcier" and Montrer.trouver("vorndrack")["id"] == "vorndrak"
		and Montrer.trouver("res://project.godot").is_empty(), "un autre nom, une faute, un chemin refusé")
	_verifier("/montrer cethiel" in Commandes.executer("/montrer"), "seule, elle donne la liste")


func _les_dragons() -> void:
	print("--- les deux dragons")
	var pv: int = root.get_node("Joueur").personnage.obtenir_pv()
	var dit := Commandes.executer("/montrer cethiel vorndrak")
	await physics_frame
	var corps := _montres()
	_verifier(corps.size() == 2, "deux corps : %s" % dit.get_slice("\n", 0))
	if corps.size() != 2:
		return
	var ecart: float = corps[0].global_position.distance_to(corps[1].global_position)
	_verifier(ecart >= 15.0 + (14.0 + 28.0) / 2.0 - 0.1, "15 m de vide entre leurs corps (%.0f m de milieu à milieu)" % ecart)
	var devant := Vector3(sin(_heros.cap), 0.0, cos(_heros.cap))
	_verifier(corps.all(func(c: Node3D) -> bool: return (c.global_position - _heros.global_position).dot(devant) > 10.0), "devant le héros")
	_verifier(corps[0].global_basis.z.normalized().dot(-devant) > 0.99, "tournés vers lui")
	_verifier(corps.all(func(c: Node3D) -> bool: return c.find_children("*", "AnimationPlayer", true, false)[0].is_playing()), "ils respirent")
	var avant: Array = corps.map(func(c: Node3D) -> Vector3: return c.global_position)
	for i in 180:
		await physics_frame
	_verifier(corps[0].global_position == avant[0] and corps[1].global_position == avant[1], "trois secondes après, ils n'ont pas bougé")
	_verifier(get_nodes_in_group("ennemis").is_empty() and get_nodes_in_group("boss").is_empty(), "personne n'entre dans le combat")
	_verifier(_sans_corps_dur(corps), "aucune collision")
	_verifier(root.get_node("Joueur").personnage.obtenir_pv() == pv, "le héros n'a rien perdu")
	Commandes.executer("/montrer vorndrak geste=vol")
	_verifier(_montres().size() == 1 and _montres()[0].find_children("*", "AnimationPlayer", true, false)[0].current_animation == "vol",
		"un autre appel remplace le premier, et le geste demandé est joué")
	Commandes.executer("/montrer rien")
	_verifier(_montres().is_empty(), "/montrer rien les enlève")


func _sans_corps_dur(corps: Array) -> bool:
	return corps.all(func(c: Node3D) -> bool:
		return ([c] + c.find_children("*", "CollisionObject3D", true, false)).all(func(n: Node) -> bool:
			return not n is CollisionObject3D or n.collision_layer == 0))


func _chacun() -> void:
	print("--- chacun son tour")
	for fiche: Dictionary in Montrer.donnees()["modeles"]:
		var fait: Dictionary = await Commandes.appeler("montrer", _demande({"modele": fiche["id"]}))
		for i in 3:
			await physics_frame
		var corps := _montres()
		_verifier(fait["ok"] and corps.size() == 1 and _sans_corps_dur(corps) and not corps[0].is_in_group("pnj")
			and not corps[0].find_children("*", "MeshInstance3D", true, false).is_empty(), "%s : %s" % [fiche["id"], fait["texte"].get_slice("\n", 0)])
	Montrer.enlever(self)


# Comme la porte : les valeurs par défaut sont ajoutées, la demande est contrôlée.
func _demande(recus: Dictionary) -> Dictionary:
	_verifier(Commandes.refus_de("montrer", recus) == "", "demande acceptée : %s" % recus["modele"])
	return recus


func _les_refus() -> void:
	print("--- les refus")
	_verifier("Je ne sais pas montrer" in Commandes.executer("/montrer chaise"), "un nom inconnu : la liste, et rien n'est posé")
	_verifier(_montres().is_empty(), "rien n'est posé")
	_verifier(not Commandes.change_la_partie("montrer"), "elle ne change pas la partie")
	_verifier("Rien n'était montré" in Commandes.executer("/montrer rien"), "/montrer rien sans rien : elle le dit")


# Sur la vraie carte d'essai : ce qu'on montre est ce qu'on combat.
func _le_corps_du_combat() -> void:
	print("--- le corps du combat")
	change_scene_to_file("res://scenes/essai.tscn")
	for i in 90:
		await physics_frame
	var boss: Node3D = current_scene.get_node("Essais/BossDragon/BossDragon")
	var volant: Node3D = current_scene.get_node("Essais/DragonVolant")
	var attendus := [boss.modele_racine.get_child(0), volant._animation.owner]
	Commandes.executer("/montrer cethiel vorndrak")
	await physics_frame
	var corps := _montres()
	_verifier(corps.size() == 2, "les deux dragons sont posés")
	for i in mini(corps.size(), 2):
		var vrai: Node3D = attendus[i]
		_verifier(corps[i].scene_file_path == vrai.scene_file_path, "%s : le même corps que dans le combat, %s" % [["Cethiel", "Vorndrak"][i], corps[i].scene_file_path.get_file()])
		_verifier(is_equal_approx(corps[i].global_basis.get_scale().x, vrai.global_basis.get_scale().x), "à la même taille")
		_verifier(corps[i].find_children("*", "AnimationPlayer", true, false)[0].is_playing(), "il respire")
		_verifier(corps[i].get_world_3d() == vrai.get_world_3d() and absf(corps[i].global_position.y - current_scene.get_node("Player").global_position.y) < 25.0, "près du sol, au niveau du héros")
	Commandes.executer("/montrer rien")
	current_scene.free()
