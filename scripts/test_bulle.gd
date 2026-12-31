extends SceneTree
## =============================================================================
## test_bulle.gd — La bulle et l'esquive arrêtent tout ; le chevalier encaisse
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_bulle.gd
## Règle du game designer (#239). La protection est en un seul endroit,
## Personnage.modifier_pv : une attaque ajoutée plus tard est arrêtée aussi. Le
## dernier contrôle relit le code et refuse une façon d'atteindre le héros qui
## passerait à côté.
##
## Aussi, avec les mêmes attaques : le chevalier survit à une attaque mortelle de
## dragon (encaisse.gd), et la ligne de journal de chaque combat contre Cethiel.
##
## Et la touche 5 de chaque classe, qui part même étourdi et qui relève (système
## « touche_5_etourdi », Jeanzantest seulement) : avec la vraie touche, contre le vrai
## coup de patte de Cethiel et le souffle qui le suit.

const Cartes := preload("res://scripts/cartes.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Explosion := preload("res://scripts/explosion.gd")
const AutoAttaque := preload("res://scripts/auto_attaque.gd")
const PLAINE := Vector3(-110.0, 0.2, 60.0)
## Tenue, arme, main gauche, sort de la touche 5.
const SURVIES := [["cuirasse", "epee", "ecu", "blocage"], ["cape_elfe", "arc", "anneau_elfique", "esquive"],
	["robe_magicien", "baton", "livre_magicien", "bouclier_magique"], ["cuirasse", "hache", "", "parade"]]

## Ce qui touche aux points de vie, à la place ou à l'état du héros sans passer par
## CombatJoueur ou StatsVitales, et pourquoi la bulle n'a pas à l'arrêter.
const CONNUS := {
	"archer_porte.gd": "la vie de l'archer, tué par la chute de son éléphant ; jamais celle du héros",
	"canon.gd": "le joueur y entre de lui-même",
	"boss.gd": "le corps de Cethiel est solide, on n'entre pas dedans",
	"commande_kill.gd": "/kill achève l'ennemi visé ; jamais le héros",
	"debug_agent.gd": "pilotage du jeu, pour les tests",
	"etourdissement.gd": "appliquer() refuse sous la bulle",
	"evenement_manche.gd": "met les acteurs et le héros en place",
	"gare.gd": "le joueur monte de lui-même dans le train ; un corps resté sur la voie est posé à côté, sans être blessé",
	"gestes_boss.gd": "/geste, que le joueur a demandé : il le ramène d'où il est parti, sans rien lui coûter",
	"hors_carte.gd": "ramène au départ après une chute hors de la carte",
	"mise_en_scene.gd": "met les acteurs et le héros en place",
	"montrer.gd": "les modèles que /montrer pose devant le héros, jamais lui",
	"panneau_essais.gd": "voyage choisi par le joueur",
	"panneau_f1.gd": "voyage choisi par le joueur",
	"personnage.gd": "le seul endroit de la protection",
	"plongeon.gd": "le plongeon et son rebond, que le joueur a choisis ; sa chute blesse par stats_vitales.gd",
	"porte_battante.gd": "un battant qui se ferme écarte celui qui est dans le passage, sans le blesser",
	"pouvoirs.gd": "la téléportation du magicien",
	"retour_au_spawn.gd": "retour après la mort",
	"sauvegarde.gd": "partie relue",
	"sorts_talents.gd": "la téléportation de l'arbre de talents, sur la carte d'essai",
	"stats_vitales.gd": "passe par personnage.gd (stats_vitales_joueur.gd)",
	"tremplin.gd": "le joueur y entre de lui-même",
	"vieille_bete.gd": "la secousse : jeter() s'arrête sous la bulle (test_vieille_bete.gd)",
	"vol_mj.gd": "le vol de la longue-vue, que le joueur a choisi",
	"vol_plane.gd": "le vol, que le joueur a choisi",
}

var _echecs := 0
var _morts := 0
var _lances := []  # les sorts partis sur cette carte
var _donnees: Node
var _joueur: CharacterBody3D
var _combat: Node
var _pouvoirs: Node
var _attaques: Node
var _boss: Node3D
var _sol: Vector3
var _sort := "bouclier_magique"  # la protection à l'essai


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _temps(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await physics_frame


func _ouvrir_la_carte(carte: String) -> void:
	change_scene_to_file(Cartes.ACCUEIL)
	await _temps(0.2)
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _temps(0.5)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	_joueur = current_scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_pouvoirs = _combat.pouvoirs
	_lances = []
	_combat.capacite_lancee.connect(func(capacite: Dictionary) -> void: _lances.append(capacite["id"]))


# La carte, un magicien qui a sa bulle, et les deux dragons en place.
func _ouvrir() -> void:
	await _ouvrir_la_carte("jeanzantest")
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	var evenement := get_first_node_in_group("evenement_manche")
	await evenement._presenter("dragon_volant", true)
	_attaques = evenement._acteur("dragon_volant").get_node("Attaques")
	_attaques.set_physics_process(false)
	_boss = get_first_node_in_group("boss")
	_boss._joueur = _joueur
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 1})
	_donnees.personnage.definir_niveau(8)
	for piece in ([["torse", "robe_magicien"], ["arme", "baton"]] if _sort == "bouclier_magique" else [["torse", "cape_elfe"], ["arme", "arc"]]):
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
	_pouvoirs._finir_l_esquive()
	_combat.interrompre()
	_combat._recharges.clear()
	_donnees.personnage.restaurer_tout()
	return _combat.lancer(_sort)


func _lancer() -> void:
	_donnees = root.get_node("Joueur")
	_donnees.personnage.pv_change.connect(func(pv: int, _maximum: int) -> void: _morts += int(pv <= 0))
	for sort in ["bouclier_magique", "esquive"]:
		_sort = sort
		print("\n===== %s =====" % Catalogue.obtenir_capacite(sort)["nom"])
		await _ouvrir()
		await _chaque_attaque()
		if sort == "bouclier_magique":
			await _a_l_ecran()
		await _le_mur_de_feu()
		await _changer_de_carte()
	await _le_chevalier_encaisse()
	await _les_autres_meurent()
	await _le_journal_du_combat()
	await _la_touche_5_releve()
	await _etourdi_et_presse()
	await _sur_les_autres_cartes()
	_relire_le_code()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _pique() -> void:
	_attaques.zone_centre = _sol
	_attaques._impact()


# À un mètre du héros : au centre exact, le ruban de feu n'a pas de largeur.
func _flaque() -> void:
	_attaques.zone_centre = _sol + Vector3(0.0, 0.0, -1.0)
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
		"morsure et crachat du dragon vert": func() -> void: AutoAttaque.frapper(_joueur, "", 5.0),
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
				_pouvoirs.set("_bulle" if _sort == "bouclier_magique" else "_esquive", 0.0001)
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
	_verifier(not _donnees.personnage.protege and not _pouvoirs.protege() and not is_instance_valid(_pouvoirs._bulle_vue), "bulle disparue, protection finie, dans la même image")
	_combat.recevoir_degats(100)
	_verifier(_donnees.personnage.obtenir_pv() == _donnees.personnage.obtenir_pv_max() - 100, "les coups portent de nouveau")


func _a_l_ecran() -> void:
	print("\n-- On voit quand elle finit --")
	var touche: Node = current_scene.get_node("Hud").emplacements_sorts[4]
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
	_verifier(textes == ["3s", "1s", "27s"], "la touche 5 dit le temps qui reste, puis la recharge %s" % [textes])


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
	_pouvoirs.tout_arreter()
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


# --- Le chevalier encaisse (encaisse.gd) -----------------------------------------

func _porter(tenue: String, arme: String) -> void:
	if tenue == "":
		_donnees.desequiper("torse")
	else:
		_donnees.inventaire.ajouter(tenue)
		_donnees.equiper("torse", tenue)
	_donnees.inventaire.ajouter(arme)
	_donnees.equiper("arme", arme)
	await _temps(0.1)


# Un chevalier de niveau 10, 1900 points de vie, devant les deux dragons.
func _ouvrir_en_chevalier() -> void:
	await _ouvrir()
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	_donnees.personnage.definir_niveau(10)
	await _porter("cuirasse", "epee")
	await get_first_node_in_group("evenement_manche")._presenter("boss", true)
	_boss.get_node("Griffes").set_physics_process(false)
	_boss._joueur = null  # il le trouve tout seul, et ne se cogne pas à lui
	await _temps(0.1)
	await _neuf()


# En pleine forme, sans répit, Cethiel calme à dix mètres devant lui.
func _neuf() -> void:
	_boss.set_physics_process(false)
	_boss.oublier_joueur()
	_pouvoirs.tout_arreter()
	_donnees.personnage.restaurer_tout()
	await _placer(_sol)
	_boss.global_position = _sol + Vector3(0.0, 0.0, -10.0)
	_boss._tourner_vers(Vector3.BACK)


func _attaque_de_cethiel(depart: Callable) -> void:
	_boss.etat = _boss.Etat.ATTAQUE
	_boss.traque = true
	depart.call()
	_boss.set_physics_process(true)
	await _temps(3.0)
	_boss.set_physics_process(false)


func _charge_de_cethiel() -> void:
	_boss._longueur = 18.0
	_boss._charger()


func _pv() -> int:
	return _donnees.personnage.obtenir_pv()


func _le_chevalier_encaisse() -> void:
	print("\n-- Le chevalier encaisse une attaque mortelle de dragon --")
	await _ouvrir_en_chevalier()
	var reste := {}
	for cas in [["souffle, trois secondes dedans", _attaque_de_cethiel.bind(func() -> void: _boss._cracher())],
			["charge", _attaque_de_cethiel.bind(_charge_de_cethiel)],
			["météorite", _meteorite], ["piqué", _pique], ["flaque", _flaque]]:
		await _neuf()
		await cas[1].call()
		reste[cas[0]] = _pv()
	_verifier(reste.values() == [950, 950, 950, 950, 950], "1900 points de vie, il en reste la moitié %s" % [reste])

	await _neuf()
	var chevalier := _joueur.get_node("Knight")
	var encaisse: Node = _pouvoirs.encaisse
	_verifier(not encaisse._bord.visible and not encaisse._texte.visible, "rien à l'écran avant le coup")
	_combat.tuer()
	_combat.tuer()
	_pique()
	_verifier(_pv() == 950 and encaisse.en_repit(), "pendant le répit, les autres coups mortels ne touchent pas")
	var textes: Array = encaisse._texte.get_children().map(func(l: Label) -> String: return l.text)
	_verifier(encaisse._texte.is_visible_in_tree() and encaisse._bord.is_visible_in_tree() and "encaissé" in textes[0] and "te tue" in textes[1],
		"l'écran le dit %s" % [textes])
	_verifier(root.get_node("Sons").evenements.has("encaisse"), "avec son propre son")
	var opacites := {}
	for i in 60:
		await process_frame
		opacites[snappedf(encaisse._dorure.albedo_color.a, 0.01)] = true
	var habits := chevalier.find_children("*_Body", "MeshInstance3D", true, false)
	_verifier(opacites.size() == 2 and habits.all(func(m: MeshInstance3D) -> bool: return m.material_overlay == encaisse._dorure), "il clignote %s" % [opacites.keys()])
	_combat.recevoir_degats(100)
	_verifier(_pv() < 950, "les coups ordinaires, eux, comptent toujours (%d)" % _pv())
	await _temps(0.7)
	_verifier(not encaisse.en_repit() and not encaisse._bord.visible and encaisse._texte.visible
		and habits.all(func(m: MeshInstance3D) -> bool: return m.material_overlay == null), "après 1,5 s, plus rien ne brille : il est de nouveau vulnérable")
	var morts := _morts
	_combat.tuer()
	_verifier(_morts == morts + 1 and not encaisse._texte.visible, "le second coup tue, et le conseil s'efface")

	await _ouvrir_en_chevalier()
	_combat.tuer()
	morts = _morts
	_attaques._tuer(true)
	_verifier(_morts == morts + 1, "le mur de feu tue, même pendant le répit")
	_verifier(not _pouvoirs.encaisse._bord.visible and not _pouvoirs.encaisse._texte.visible, "mort, plus rien ne clignote, plus de conseil")

	await _ouvrir_en_chevalier()
	_donnees.recevoir_un_bisou()
	await _neuf()
	_combat.tuer()
	_verifier(_donnees.personnage.obtenir_pv_max() == 2185 and _pv() == 1092, "vie maximale impaire : la perte est arrondie au-dessus (%d)" % _pv())
	await _temps(1.6)
	morts = _morts
	_combat.tuer()
	_verifier(_morts == morts + 1, "deux coups le tuent, jamais trois")
	await _ouvrir_en_chevalier()
	_combat.tuer()
	await _porter("cuirasse", "arc")
	morts = _morts
	_verifier(not _pouvoirs.encaisse.en_repit(), "l'épée rangée, le répit finit")
	_combat.tuer()
	_verifier(_morts == morts + 1, "et le coup suivant tue")


# Après une mort, le héros est de retour et peut jouer.
func _revenir() -> void:
	await _temps(1.0)
	for i in 1800:
		await process_frame
		var fin = current_scene.get_node("Vagues")._ecran  # l'écran de fin attend « Recommencer »
		if fin != null and fin.est_ouvert():
			fin._fermer()
		if _donnees.personnage.est_vivant() and not _joueur.get_node("RetourAuSpawn").en_cours():
			return


# Sans le set complet, une attaque de dragon tue d'un coup, comme avant.
func _les_autres_meurent() -> void:
	print("\n-- Les autres meurent d'un coup --")
	for cas in [["cape_elfe", "arc"], ["robe_magicien", "baton"], ["", "epee"], ["cape_elfe", "epee"],
			["cuirasse", "arc"], ["cuirasse", "arbalete"], ["cuirasse", "baton"]]:
		await _revenir()
		_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
		_donnees.personnage.definir_niveau(10)
		await _porter(cas[0], cas[1])
		_donnees.personnage.restaurer_tout()
		var pleine := _pv()
		var morts := _morts
		_combat.tuer()
		_verifier(pleine == 1900 and _morts == morts + 1, "%s, %s" % [cas[0] if cas[0] != "" else "sans tenue", cas[1]])


func _lignes_de_combat() -> Array:
	return current_scene.get_node("Essais/EvenementManche").journal.filter(func(l: String) -> bool: return l.begins_with("combat contre"))


func _le_journal_du_combat() -> void:
	print("\n-- Chaque combat contre Cethiel laisse une ligne au journal --")
	await _ouvrir_en_chevalier()
	_donnees.ameliorations.charger_dictionnaire({"acquises": {"degats_melee": 2}, "paliers_choisis": 2})
	await _neuf()
	_boss.etat = _boss.Etat.ATTAQUE
	_boss.global_position = _sol + Vector3(0.0, 0.0, -20.0)
	await _temps(3.0)
	_boss.global_position = _sol + Vector3(0.0, 0.0, -6.0)
	await _temps(1.0)
	_verifier(_lignes_de_combat().is_empty(), "rien pendant le combat")
	_boss._tuer_le_joueur("charge")
	await _temps(1.6)
	_boss._tuer_le_joueur("souffle")
	await _temps(0.1)
	var lignes := _lignes_de_combat()
	var ligne: String = "" if lignes.is_empty() else lignes[0]
	_verifier(lignes.size() == 1 and ["Cethiel perdu", "Chevalier", "Épée (commun)", "niveau 10", "degats_melee x2", "tué par : souffle de Cethiel"].all(
		func(m: String) -> bool: return m in ligne), "perdu : « %s »" % ligne)
	var part := RegEx.create_from_string(", (\\d+) s, (\\d+) %").search(ligne)
	_verifier(part != null and absi(part.get_string(1).to_int() - 6) <= 1 and absi(part.get_string(2).to_int() - 46) <= 8, "sa durée et le temps à portée d'épée")
	await _ouvrir_en_chevalier()
	_boss.subir_degats(1)
	await _temps(0.5)
	_boss.subir_degats(9999999)
	await _temps(0.2)
	lignes = _lignes_de_combat()
	_verifier(lignes.size() == 1 and "gagné" in lignes[0] and "niveau 10" in lignes[0] and not "tué par" in lignes[0], "gagné : %s" % [lignes])


# --- Étourdi, la touche 5 part quand même -------------------------------------------

func _taper(touche: Key) -> void:
	for appui in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = touche
		evenement.pressed = appui
		Input.parse_input_event(evenement)
	Input.flush_buffered_events()


# Au niveau 10, habillé, en pleine forme, tous ses sorts prêts.
func _s_habiller(survie: Array) -> void:
	if not _donnees.personnage.est_vivant():
		await _ouvrir_en_chevalier()  # la mort refait Cethiel
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	_donnees.personnage.definir_niveau(10)
	await _porter(survie[0], survie[1])
	if survie[2] == "":
		_donnees.desequiper("bouclier")
	else:
		_donnees.inventaire.ajouter(survie[2])
		_donnees.equiper("bouclier", survie[2])
	await _neuf()
	_combat.interrompre()
	_combat._recharges.clear()
	_lances.clear()


# Cethiel, de face et à portée de patte, frappe le sol. Son souffle suit, trois secondes après.
func _coup_de_patte() -> void:
	_boss.global_position = _sol + Vector3(0.0, 0.0, -6.0)
	_boss.etat = _boss.Etat.ATTAQUE
	_boss.traque = true
	_boss.preparer_coup_de_pied()
	_boss.set_physics_process(true)
	for i in 120:
		await physics_frame
		if _boss.phase == _boss.Phase.RECUL:
			return


func _fin_du_souffle() -> void:
	for i in 300:
		if not _boss.phase in [_boss.Phase.RECUL, _boss.Phase.SOUFFLE]:
			break
		await physics_frame
	_boss.set_physics_process(false)


# Debout, sans signe ni temps affiché, et l'animation ordinaire a repris la main.
func _bien_releve() -> Array:
	var etat := _joueur.get_node(Etourdissement.NOM)
	var tete: float = (etat._squelette.global_transform * etat._squelette.get_bone_global_pose(etat._tete)).origin.y \
		- _joueur.global_position.y
	var clip := String(_joueur.get_node("AnimationPlayer").current_animation)
	return [not etat.se_voit() and not etat._calque.visible and tete > 1.0 and not clip.begins_with("etourdi/")
		and _joueur.get_node("ArbreAnimation").active, "tête à %.2f m, clip « %s »" % [tete, clip]]


func _la_touche_5_releve() -> void:
	print("\n-- Étourdi par Cethiel, la touche 5 sauve du souffle --")
	await _ouvrir_en_chevalier()
	for survie: Array in SURVIES:
		# Tapée tout de suite, il faut sortir de la zone rouge ; tapée tard, elle couvre le feu.
		for cas in [["tout de suite, puis il court", 0.1, true], ["au dernier moment, sans bouger", 2.5, false]]:
			await _s_habiller(survie)
			var morts := _morts
			var pv := _pv()
			await _coup_de_patte()
			var etourdi := Etourdissement.est_etourdi(_joueur)
			if cas[2]:
				Input.action_press("avancer")
			await _temps(cas[1])
			var cloue := _joueur.global_position.distance_to(_sol) < 0.2 and Etourdissement.est_etourdi(_joueur)
			_taper(KEY_5)
			var parti: bool = _lances == [survie[3]] and not Etourdissement.est_etourdi(_joueur) \
				and (_combat.bouclier_leve() or _pouvoirs.protege())
			await _temps(0.3)
			var releve := _bien_releve()
			await _fin_du_souffle()
			Input.action_release("avancer")
			_verifier(etourdi and cloue and parti and releve[0] and _morts == morts and _pv() == pv,
				"%s, %s : vivant, %d PV sur %d (étourdi %s, cloué %s, parti %s, %s)" % [survie[3], cas[0], _pv(), pv, etourdi, cloue, parti, releve[1]])
	await _s_habiller(SURVIES[2])
	var avant := _morts
	await _coup_de_patte()
	await _fin_du_souffle()
	_verifier(_morts == avant + 1, "sans la touche 5, il meurt")


func _etourdi_et_presse() -> void:
	print("\n-- Étourdi : ce qui reste bloqué, et la touche 5 martelée --")
	await _ouvrir_en_chevalier()
	for survie: Array in SURVIES:
		var sort: String = survie[3]
		await _s_habiller(survie)
		_pouvoirs.remplir_la_jauge()
		var place := _joueur.global_position
		Etourdissement.appliquer(_joueur, 2.0)
		Input.action_press("avancer")
		for touche: Key in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_6]:
			_taper(touche)
			await _temps(0.1)
		Input.action_press("sauter")
		await _temps(0.2)
		Input.action_release("sauter")
		Input.action_release("avancer")
		_verifier(_lances.is_empty() and Etourdissement.est_etourdi(_joueur) and _joueur.global_position.distance_to(place) < 0.05,
			"%s : les autres touches, la marche et le saut restent bloqués %s" % [survie[0], _lances])

		var reste: float = _joueur.get_node(Etourdissement.NOM).restant
		_combat._recharges[sort] = 10.0
		_taper(KEY_5)
		_combat._recharges.clear()
		var mana: int = _combat.stats.mana_courante
		_combat.stats.consommer_mana(mana)
		_taper(KEY_5)
		_verifier(_lances.is_empty() and _joueur.get_node(Etourdissement.NOM).restant == reste and reste > 0.0
			and not _combat.bouclier_leve() and not _pouvoirs.protege(), "%s : en recharge ou sans mana, elle ne part pas et il reste étourdi" % sort)

		await _s_habiller(survie)
		Etourdissement.appliquer(_joueur, 2.0)
		await _temps(0.3)
		mana = _combat.stats.mana_courante
		for i in 3:
			_taper(KEY_5)
		var depense: int = mana - _combat.stats.mana_courante
		var recharges := 0
		var avant := 0.0
		for i in 300:
			_taper(KEY_5)
			await physics_frame
			recharges += int(_combat.recharge_restante(sort) > avant)
			avant = _combat.recharge_restante(sort)
		_verifier(_lances.count(sort) == 1 and recharges == 1 and depense == int(Catalogue.obtenir_capacite(sort)["cout_mana"]),
			"%s : martelée, une seule activation, une seule recharge, un seul coût (%d, %d, %d mana)" % [sort, _lances.count(sort), recharges, depense])


func _sur_les_autres_cartes() -> void:
	print("\n-- Rien de tout cela sur les deux autres cartes --")
	for carte in ["essai", "jeu"]:
		await _ouvrir_la_carte(carte)
		await _porter("cuirasse", "epee")
		_donnees.personnage.restaurer_tout()
		Etourdissement.appliquer(_joueur, 1.0)
		_lances.clear()
		for touche: Key in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]:
			_taper(touche)
			await _temps(0.05)
		var refuse: bool = _lances.is_empty() and not _combat.lancer("blocage") and Etourdissement.est_etourdi(_joueur)
		await _temps(1.0)
		_verifier(refuse and _combat.lancer("blocage"), "%s : étourdi, aucune touche ne part, la 5 non plus %s" % [carte, _lances])
		_combat.interrompre()
		var cethiel: Node3D = get_first_node_in_group("boss")
		if carte == "essai":
			cethiel.subir_degats(1)
			await _temps(0.2)
		var morts := _morts
		_combat.tuer()
		_verifier(_morts == morts + 1 and not Styles.set_complet(_donnees), "%s : cuirasse et épée, mort d'un coup" % carte)
		if carte == "essai":
			await _temps(0.1)
			_verifier(_lignes_de_combat().is_empty(), "et pas de ligne de combat")


# Une nouvelle façon d'atteindre le héros doit être rangée dans CONNUS, avec sa raison.
func _relire_le_code() -> void:
	print("\n-- Rien ne passe à côté --")
	var motif := RegEx.create_from_string("personnage\\.definir_pv\\(0|pv_courants\\s*-?=[^=]|_points_de_vie\\s*-?=[^=]"
		+ "|(joueur|_corps|\\bcorps)\\.(velocity|global_position)\\s*[-+]?=[^=]|\\bjoueur\\.move_and_collide\\(|\\.decoller\\(|_reaction_du_heros|restant\\s*=\\s*maxf\\(etat")
	var inconnus := []
	for fichier in DirAccess.get_files_at("res://scripts"):
		if fichier.get_extension() != "gd" or fichier.begins_with("test_") or fichier in CONNUS \
				or fichier in ["bench.gd", "banc_combat.gd", "stats_vitales_joueur.gd"]:  # deux bancs d'essai, jamais posés en jeu
			continue
		for ligne in FileAccess.get_file_as_string("res://scripts/" + fichier).split("\n"):
			if not ligne.strip_edges().begins_with("#") and motif.search(ligne) != null:
				inconnus.append("%s : %s" % [fichier, ligne.strip_edges()])
	_verifier(inconnus.is_empty(), "aucune autre façon de blesser, tuer ou pousser le héros %s" % [inconnus])
