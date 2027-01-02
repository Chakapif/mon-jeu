extends SceneTree
## =============================================================================
## test_siege_mercenaires.gd — Les mercenaires du siège se battent, et on les frappe
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_siege_mercenaires.gd
## Recrutés entre deux vagues, ils tiennent la grande porte. Trois squelettes d'une vague
## passent devant eux : ils s'arrêtent pour les frapper (mission.gd), les mercenaires
## répondent, et ceux qui restent reprennent leur route de vague. N'écrit que dans un fichier
## à lui. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const Siege := preload("res://scripts/siege_deux_temps/siege_deux_temps.gd")
const Marche := preload("res://scripts/marche_de_vague.gd")
const Mission := preload("res://scripts/mission.gd")
const CHEMIN := "user://test_siege_mercenaires.json"
const HEROS := Vector3(96.0, 1.0, 12.0)  # dans la cour, loin de la grande porte
const COMBAT_S := 40.0

var _echecs := 0
var _joueur: Node
var _siege: Node
var _vagues: Node
var _journal: Array[String] = []  # les lignes « [siège] » et « [combat] »


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _noter(ligne: String) -> void:
	if ligne.begins_with("[siège] ") or ligne.begins_with("[combat] "):
		_journal.append(ligne)


func _au_journal(morceau: String) -> bool:
	return _journal.any(func(l: String) -> bool: return l.contains(morceau))


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	Horloge.imposee = -1
	root.get_node("Debug").ligne_notee.connect(_noter)
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	var scene: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	for i in 20:
		await physics_frame
	_joueur = root.get_node("Joueur")
	_joueur.personnage.immortel = true
	var corps: CharacterBody3D = current_scene.get_node("Player")
	corps.global_position = HEROS
	corps.reset_physics_interpolation()
	for ennemi in get_nodes_in_group("ennemis"):
		if not ennemi.has_meta("origine"):
			ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_siege = get_first_node_in_group(Siege.GROUPE)
	_vagues = current_scene.get_node("Vagues")
	_verifier(_siege != null, "le siège est posé")
	if _siege == null:
		quit(1)
		return
	var compagnie: Node = _siege.compagnie
	_verifier(not _siege.commence() and not compagnie._recruteur.visible, "avant le siège, pas de recruteur")
	_siege.commencer("essai")
	_verifier(compagnie._recruteur.visible, "le siège commencé, le recruteur est là")
	_joueur.inventaire.gagner_pieces(int(_siege.reglages["mercenaires"]["prix"]))
	_verifier(compagnie.recruter() and compagnie.debout().size() == 5, "cinq mercenaires recrutés")
	for i in 120:
		await physics_frame
	var sans_geste := []
	for m: Node in compagnie.membres:
		for g: String in [m.anim_repos, m.anim_poursuite, m.anim_attaque, m.anim_mort]:
			if not m.lecteur.has_animation(m.bibliotheque_animations + "/" + g):
				sans_geste.append("%s : %s" % [m.fiche["nom"], g])
	_verifier(sans_geste.is_empty(), "chacun a ses gestes : repos, course, attaque, mort %s" % [sans_geste])
	_verifier(compagnie.membres.all(func(m: Node) -> bool: return not "/kaykit/" in m.chemin_modele)
		and not "/kaykit/" in str(_siege.reglages["mercenaires"]["recruteur"]["modele"]), "aucun corps de dessin animé")
	var tenues := {}
	for m: Node in compagnie.membres + [compagnie._recruteur]:
		var vue: MeshInstance3D = m.find_children("*", "MeshInstance3D", true, false)[0]
		var matiere: Variant = vue.get_surface_override_material(0)
		tenues[(matiere.albedo_color.to_html(false) if matiere is BaseMaterial3D else "modèle") + " " + str(m.get("chemin_modele"))] = true
	_verifier(tenues.size() == 6, "six tenues différentes, recruteur compris %s" % [tenues.keys()])
	await _combat(compagnie)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	Horloge.imposee = 0
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _combat(compagnie: Node) -> void:
	print("\n-- Trois squelettes passent devant eux --")
	var bouclier: Node3D = compagnie.membres[0]
	var porte: Node3D = current_scene.get_node("ChateauCassable").portes["GrandePorte"]
	var dehors := porte.to_global(Vector3(0.0, 0.0, 8.0))
	var dedans := porte.to_global(Vector3(0.0, 0.0, -20.0))
	var reglages_marche: Dictionary = current_scene.get_node("Vagues/VagueSeule").reglages["marche"]
	var squelettes: Array = []
	for i in 3:
		var lieu := dehors + Vector3(0.0, 0.5, (i - 1) * 1.5)
		var ennemi: CharacterBody3D = _vagues.poser({"id": "squelette_guerrier", "vie": 1.0, "rapide": false, "arrivee": {},
			"lieu": [lieu.x, lieu.y, lieu.z]}, 1)
		ennemi.marche = Marche.new(ennemi, reglages_marche, Vector3.ZERO)
		ennemi.marche.aller(dedans, dedans)
		squelettes.append(ennemi)
	var vie_avant: int = squelettes.reduce(func(t: int, e: Node) -> int: return t + e.personnage.obtenir_pv(), 0)
	var mercenaires_avant: int = compagnie.debout().reduce(func(t: int, m: Node) -> int: return t + m.cible.pv, 0)
	var detournes := 0
	var passe := 0.0
	while passe < COMBAT_S:
		await physics_frame
		passe += 1.0 / 60.0
		_joueur.personnage.restaurer_tout()
		detournes = maxi(detournes, squelettes.filter(func(e: Variant) -> bool:
			return is_instance_valid(e) and e.marche is Mission).size())
		if squelettes.all(func(e: Variant) -> bool: return not is_instance_valid(e) or not e.est_vivant()):
			break
	var vie_apres: int = squelettes.reduce(func(t: int, e: Variant) -> int:
		return t + (e.personnage.obtenir_pv() if is_instance_valid(e) and e.est_vivant() else 0), 0)
	var mercenaires_apres: int = compagnie.membres.reduce(func(t: int, m: Node) -> int: return t + maxi(m.cible.pv, 0), 0)
	print("  squelettes : %d -> %d de vie ; mercenaires : %d -> %d, %d debout, en %.0f s" % [
		vie_avant, vie_apres, mercenaires_avant, mercenaires_apres, compagnie.debout().size(), passe])
	_verifier(detournes > 0 and _au_journal("s'arrête pour frapper"), "les squelettes s'arrêtent pour les frapper (%d)" % detournes)
	_verifier(mercenaires_apres < mercenaires_avant, "ils sont touchés")
	_verifier(vie_apres < vie_avant and _au_journal("un mercenaire"), "et ils rendent les coups")
	_verifier(bouclier.global_position.distance_to(porte.global_position) < 25.0, "sans quitter la porte")
	for i in 30:
		await physics_frame
	var restent := squelettes.filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.est_vivant())
	_verifier(restent.all(func(e: Node) -> bool: return e.marche is Marche or e.marche is Mission and Mission.tient(e.marche.cible)),
		"chacun frappe un mercenaire debout, ou a repris sa route (%d debout)" % restent.size())
	_verifier(compagnie.etat().size() == 5, "leur vie est prête pour la partie %s" % [compagnie.etat()])
