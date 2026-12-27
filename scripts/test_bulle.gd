extends SceneTree
## =============================================================================
## test_bulle.gd — La bulle du magicien rend invincible à absolument tout
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_bulle.gd
## Règle du game designer (#239). La protection est en un seul endroit,
## Personnage.modifier_pv : une attaque ajoutée plus tard est arrêtée aussi. Le
## dernier contrôle relit le code et refuse une façon d'atteindre le héros qui
## passerait à côté.

const Cartes := preload("res://scripts/cartes.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Explosion := preload("res://scripts/explosion.gd")
const AutoAttaque := preload("res://scripts/auto_attaque.gd")
const PLAINE := Vector3(-110.0, 0.2, 60.0)

## Ce qui touche aux points de vie, à la place ou à l'état du héros sans passer par
## CombatJoueur ou StatsVitales, et pourquoi la bulle n'a pas à l'arrêter.
const CONNUS := {
	"boss.gd": "le corps de Cethiel est solide, on n'entre pas dedans",
	"debug_agent.gd": "pilotage du jeu, pour les tests",
	"etourdissement.gd": "appliquer() refuse sous la bulle",
	"evenement_manche.gd": "met les acteurs et le héros en place",
	"mise_en_scene.gd": "met les acteurs et le héros en place",
	"panneau_essais.gd": "voyage choisi par le joueur",
	"panneau_f1.gd": "voyage choisi par le joueur",
	"personnage.gd": "le seul endroit de la protection",
	"pouvoirs.gd": "la téléportation du magicien",
	"retour_au_spawn.gd": "retour après la mort",
	"sauvegarde.gd": "partie relue",
	"stats_vitales.gd": "passe par personnage.gd (stats_vitales_joueur.gd)",
	"tremplin.gd": "le joueur y entre de lui-même",
	"vol_plane.gd": "le vol, que le joueur a choisi",
}

var _echecs := 0
var _morts := 0
var _donnees: Node
var _joueur: CharacterBody3D
var _combat: Node
var _pouvoirs: Node
var _attaques: Node
var _boss: Node3D
var _sol: Vector3


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _temps(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await physics_frame


# La carte, un magicien qui a sa bulle, et les deux dragons en place.
func _ouvrir() -> void:
	change_scene_to_file(Cartes.ACCUEIL)
	await _temps(0.2)
	var scene: String = Cartes.CARTES["jeanzantest"]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _temps(0.5)
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = current_scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_pouvoirs = _combat.pouvoirs
	var evenement := get_first_node_in_group("evenement_manche")
	await evenement._presenter("dragon_volant", true)
	_attaques = evenement._acteur("dragon_volant").get_node("Attaques")
	_attaques.set_physics_process(false)
	_boss = get_first_node_in_group("boss")
	_boss._joueur = _joueur
	_donnees.ameliorations.charger_dictionnaire({"acquises": {"bouclier_magique": 1}, "paliers_choisis": 1})
	for piece in [["torse", "robe_magicien"], ["arme", "baton"]]:
		_donnees.inventaire.ajouter(piece[1])
		_donnees.equiper(piece[0], piece[1])
	_sol = _attaques._sol(PLAINE + Vector3.UP * 5.0)
	await _placer(_sol)


func _placer(ou: Vector3) -> void:
	_joueur.global_position = ou + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = 0.0
	_joueur.get_node("CameraPivot").rotation.y = PI
	await _temps(0.3)


func _lever() -> bool:
	_pouvoirs._baisser_la_bulle()
	_combat.interrompre()
	_combat._recharges.clear()
	_donnees.personnage.restaurer_tout()
	return _combat.lancer("bouclier_magique")


func _lancer() -> void:
	_donnees = root.get_node("Joueur")
	_donnees.personnage.pv_change.connect(func(pv: int, _maximum: int) -> void: _morts += int(pv <= 0))
	await _ouvrir()
	await _chaque_attaque()
	await _a_l_ecran()
	await _le_mur_de_feu()
	await _changer_de_carte()
	_relire_le_code()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _pique() -> void:
	_attaques.zone_centre = _sol
	_attaques._impact()


func _flaque() -> void:
	_attaques.zone_centre = _sol
	_attaques._allumer_la_flaque()
	_attaques._horloge += 1.5
	_attaques._faire_vivre_le_feu(0.0, _joueur.global_position, _joueur.global_position)
	for flaque in _attaques.flaques:
		flaque.retirer()


func _meteorite() -> void:
	var salve: Node = _boss.get_node("SalveMeteores")
	salve.zones.assign([_sol])
	salve._dessiner(_sol)
	salve._meteores = [null]
	salve._exploser(0)
	salve.annuler()


func _squelette() -> void:
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_hache"
	current_scene.add_child(ennemi)
	ennemi._joueur = _joueur
	ennemi._impact_dans = 0.0
	ennemi._attaquer(0.1, Vector3.FORWARD, true)
	ennemi.free()


func _gardien() -> void:
	var gardien: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	gardien.set_script(load("res://scripts/gardien.gd"))
	gardien.id_pnj = "gardien_ogre"
	gardien.reglage = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/gardiens_iles.json"))["monstres"]["gardien_ogre"]
	gardien.centre_ile = _sol
	gardien.rayon_ile = 10.0
	gardien.marge_bord = 1.0
	current_scene.add_child(gardien)
	gardien._joueur = _joueur
	gardien.zones = [gardien._zone(_sol, 6.0)]
	gardien._dessiner(gardien.zones[0])
	gardien.annonce = 0.0
	gardien._preparer_l_impact(0.1)
	gardien.free()


# Tout, à la première image de la bulle et à la dernière.
func _chaque_attaque() -> void:
	print("\n-- Chaque attaque, au début et à la fin de la bulle --")
	var attaques := {
		"coup mortel": func() -> void: _combat.tuer(),
		"coup mortel imparable": func() -> void: _combat.tuer(true),
		"dégâts": func() -> void: _combat.recevoir_degats(999999),
		"dégâts sans passer par le combat": func() -> void: _joueur.get_node("StatsVitales").blesser(999999),
		"dégâts directs au personnage": func() -> void: _donnees.personnage.modifier_pv(-999999),
		"explosion": func() -> void: Explosion.blesser(_joueur, 999999),
		"griffes, souffle et charge de Cethiel": func() -> void: _boss._tuer_le_joueur(),
		"morsure et crachat du dragon vert": func() -> void: AutoAttaque.frapper(_joueur, 5.0),
		"mur de feu": func() -> void: _attaques._tuer(true),
		"piqué": _pique, "flaque de feu": _flaque, "météorite": _meteorite,
		"coup de squelette": _squelette, "zone d'un gardien": _gardien,
		"étourdissement": func() -> void: Etourdissement.appliquer(_joueur, 2.0),
	}
	for nom: String in attaques:
		var fautes := []
		for moment in ["début", "fin"]:
			await _placer(_sol)
			var levee := _lever()
			if moment == "fin":
				await _temps(0.2)
				_pouvoirs._bulle = 0.0001
			var morts := _morts
			var place := _joueur.global_position
			attaques[nom].call()
			var pv: int = _donnees.personnage.obtenir_pv()
			if not levee or _morts > morts or pv != _donnees.personnage.obtenir_pv_max() \
					or Etourdissement.est_etourdi(_joueur) or _joueur.global_position != place:
				fautes.append("%s (%d PV)" % [moment, pv])
		_verifier(fautes.is_empty(), "%s : rien ne passe %s" % [nom, fautes])
	await _placer(_sol)
	_lever()
	await _temps(3.1)
	_verifier(not _donnees.personnage.protege and not is_instance_valid(_pouvoirs._bulle_vue), "bulle disparue, protection finie, dans la même image")
	_combat.recevoir_degats(100)
	_verifier(_donnees.personnage.obtenir_pv() == _donnees.personnage.obtenir_pv_max() - 100, "les coups portent de nouveau")


func _a_l_ecran() -> void:
	print("\n-- On voit quand elle finit --")
	var touche: Node = current_scene.get_node("Hud").emplacements_sorts[3]
	await _placer(_sol)
	_lever()
	await _temps(0.1)
	var textes := [touche.etiquette_recharge.text]
	var opacites := {}
	for i in 100:
		await physics_frame
		opacites[snappedf(_pouvoirs._bulle_vue.mesh.material.albedo_color.a, 0.01)] = true
	_verifier(opacites.size() == 1, "elle ne clignote pas pendant ses deux premières secondes %s" % [opacites.keys()])
	await _temps(0.3)
	textes.append(touche.etiquette_recharge.text)
	var changements := 0
	var avant := -1.0
	while is_instance_valid(_pouvoirs._bulle_vue) and _pouvoirs._bulle > 0.0:
		var opacite: float = _pouvoirs._bulle_vue.mesh.material.albedo_color.a
		changements += int(avant >= 0.0 and opacite != avant)
		avant = opacite
		await physics_frame
	_verifier(changements >= 6, "elle clignote pendant la dernière (%d changements)" % changements)
	await _temps(0.1)
	textes.append(touche.etiquette_recharge.text)
	_verifier(textes == ["3s", "1s", "27s"], "la touche 4 dit le temps qui reste, puis la recharge %s" % [textes])


# Une bande de feu allumée, solide comme pendant la chasse, en travers du chemin.
func _allumer_le_mur() -> void:
	var arc: Node3D = _attaques.arcs[0]
	arc.bloquant = true
	var points := PackedVector3Array()
	var bords := PackedVector3Array()
	var heures := PackedFloat32Array()
	var fumee := PackedByteArray()
	for i in 13:
		var ici := _attaques._sol(Vector3(_sol.x - 12.0 + i * 2.0, 5.0, _sol.z + 7.0)) as Vector3
		points.append(ici)
		bords.append(ici + Vector3(0.0, 0.0, -2.0))
		bords.append(ici + Vector3(0.0, 0.0, 2.0))
		heures.append(_attaques._horloge - 1.0)
		fumee.append(0)
	arc.poser(points, bords, heures, {}, fumee)


# Court vers le mur ; [param arret_z] : s'y arrête à cette distance (INF : jamais).
# Renvoie [mètres parcourus, vivant, seconde de la mort].
func _courir(duree: float, arret_z := INF) -> Array:
	var morts := _morts
	var mort_a := -1.0
	Input.action_press("avancer")
	for i in roundi(duree * 60.0):
		var avant := _joueur.global_position
		await physics_frame
		if _joueur.global_position.z - _sol.z >= arret_z:
			Input.action_release("avancer")
		_attaques._faire_vivre_le_feu(1.0 / 60.0, avant, _joueur.global_position)
		if _morts > morts:
			mort_a = i / 60.0
			break
	Input.action_release("avancer")
	return [_joueur.global_position.z - _sol.z, _morts == morts, mort_a]


func _le_mur_de_feu() -> void:
	print("\n-- Traverser le mur de feu du dragon vert --")
	await _placer(_sol)
	_allumer_le_mur()
	_lever()
	var course := await _courir(1.6)
	_verifier(course[1] and course[0] > 11.0 and _donnees.personnage.obtenir_pv() == _donnees.personnage.obtenir_pv_max(),
		"bulle levée : il traverse et ressort vivant de l'autre côté (%.1f m)" % course[0])
	await _placer(_sol)
	_allumer_le_mur()
	_lever()
	course = await _courir(4.0, 7.0)
	_verifier(not course[1] and course[2] > 2.8 and course[2] < 3.2, "bulle finie au milieu du feu : mort (à %.2f s)" % course[2])
	await _ouvrir()
	_allumer_le_mur()
	_pouvoirs._baisser_la_bulle()
	course = await _courir(2.0)
	_verifier(not course[1] and course[0] < 9.0, "sans bulle : il ne passe pas et meurt (%.1f m)" % course[0])


func _changer_de_carte() -> void:
	print("\n-- Quitter la carte sous la bulle --")
	await _ouvrir()
	_lever()
	var protege: bool = _donnees.personnage.get("protege") == true
	change_scene_to_file(Cartes.ACCUEIL)
	await _temps(0.3)
	_verifier(protege and not _donnees.personnage.protege, "la protection ne suit pas le héros ailleurs")


# Une nouvelle façon d'atteindre le héros doit être rangée dans CONNUS, avec sa raison.
func _relire_le_code() -> void:
	print("\n-- Rien ne passe à côté --")
	var motif := RegEx.create_from_string("personnage\\.definir_pv\\(0|pv_courants\\s*-?=[^=]|_points_de_vie\\s*-?=[^=]"
		+ "|(joueur|_corps|\\bcorps)\\.(velocity|global_position)\\s*[-+]?=[^=]|\\bjoueur\\.move_and_collide\\(|\\.decoller\\(|_reaction_du_heros|restant\\s*=\\s*maxf\\(etat")
	var inconnus := []
	for fichier in DirAccess.get_files_at("res://scripts"):
		if fichier.get_extension() != "gd" or fichier.begins_with("test_") or fichier in CONNUS \
				or fichier in ["bench.gd", "stats_vitales_joueur.gd"]:
			continue
		for ligne in FileAccess.get_file_as_string("res://scripts/" + fichier).split("\n"):
			if not ligne.strip_edges().begins_with("#") and motif.search(ligne) != null:
				inconnus.append("%s : %s" % [fichier, ligne.strip_edges()])
	_verifier(inconnus.is_empty(), "aucune autre façon de blesser, tuer ou pousser le héros %s" % [inconnus])
