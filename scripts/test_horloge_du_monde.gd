extends SceneTree
## =============================================================================
## test_horloge_du_monde.gd — Ce qui arrive tout seul : vagues, dragons, îles
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_horloge_du_monde.gd
## Le temps du monde est poussé à la main (avancer()) ; la partie passe par le vrai fichier.

const Cartes := preload("res://scripts/cartes.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const ChateauFrappe := preload("res://scripts/chateau_frappe.gd")
const CHEMIN := "user://test_horloge_du_monde.json"
const CHEMIN_SIEGE := "user://test_horloge_du_monde_siege.json"
const LOIN := Vector3(-90.0, 1.0, -20.0)    # à 180 m du château
const DEVANT := Vector3(52.0, 1.0, 0.0)     # devant la grande porte
const SANS_SIGNES := ["etoiles"]  # arrive sans prévenir, exprès (pluie_d_etoiles.gd)
const ATTENDUS := 60  # vérifications : moins, c'est que le test s'est arrêté en route

var _nb := 0
var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D
var _vagues: Node
var _seule: Node
var _horloge: Node
var _vus: Array = []
## Ici, ils viennent à leur heure même pendant l'histoire. La règle : test_dragons_a_leur_quete.gd.
var _dragons_a_leur_heure := true


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _aller(scene: String) -> void:
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break


func _secondes(s: float) -> void:
	for i in ceili(s * 60.0):
		if _joueur.personnage.est_vivant():
			_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
		await physics_frame


func _ouvrir(carte := "essai") -> void:
	await _aller(Cartes.CARTES[carte]["scene"])
	_joueur = root.get_node("Joueur")
	_corps = current_scene.get_node("Player")
	_vagues = current_scene.get_node_or_null("Vagues")
	_horloge = get_first_node_in_group("horloge_du_monde")
	if _horloge != null and _dragons_a_leur_heure:
		_horloge.reglages["evenements"]["dragons"]["pendant_l_histoire"] = true
	_seule = _vagues.get_node_or_null("VagueSeule") if _vagues != null else null
	_joueur.personnage.immortel = true  # le feu des dragons tue d'un coup
	for i in 20:
		await physics_frame
	# Les ennemis de la carte tueraient le héros pendant les mesures.
	for ennemi in get_nodes_in_group("ennemis"):
		if not ennemi.has_meta("origine"):
			ennemi.process_mode = Node.PROCESS_MODE_DISABLED


func _quitter() -> void:
	var sauvegarde := root.get_node("Sauvegarde")
	sauvegarde.conclure()
	await _aller("res://scenes/accueil.tscn")
	sauvegarde.fermer_carte()


func _rouvrir() -> void:
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	await _ouvrir()


# Jusqu'à ce que [param quand] soit vrai, par pas d'une demi-seconde du monde.
func _avancer_jusqu_a(quand: Callable, max_s: float) -> float:
	var passe := 0.0
	while passe < max_s and not quand.call():
		_horloge.avancer(0.5)
		passe += 0.5
	return passe


func _placer(ou: Vector3) -> void:
	_corps.velocity = Vector3.ZERO
	_corps.global_position = ou
	_corps.reset_physics_interpolation()


func _tuer_la_vague() -> void:
	for i in 40:
		for ennemi in _vagues.ennemis_vivants():
			if is_instance_valid(ennemi):
				ennemi.subir_degats(10000000)
		await _secondes(0.1)
		if not _vagues.en_cours():
			return


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	await _les_autres_cartes()
	await _rouvrir()
	await _eteinte_en_essai()
	_signes_a_part()
	await _vient_seule()
	await _quitter_au_milieu()
	await _au_loin()
	await _arret_demande()
	await _appeler_pour_un_essai()
	await _qui_cede()
	await _jamais_pendant_un_boss()
	await _dragons_sans_le_heros()
	await _releves_apres_un_aller_retour()
	await _partie_d_avant()
	_verifier(_nb >= ATTENDUS, "tout a été vérifié : %d sur %d au moins" % [_nb, ATTENDUS])
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _les_autres_cartes() -> void:
	print("\n-- Jeanzantest et la carte de jeu : rien ne change --")
	Horloge.imposee = 1
	for carte in ["jeanzantest", "jeu"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		await _ouvrir(carte)
		_verifier(not Catalogue.systeme_actif("horloge_du_monde") and _horloge == null and _seule == null,
			"%s : ni horloge, ni vague qui vient seule" % carte)
		if carte == "jeanzantest":
			var evenement := get_first_node_in_group("evenement_manche")
			_verifier(evenement != null and evenement._horloge == null and not evenement._a_son_heure,
				"jeanzantest : ses dragons dépendent toujours de ses vagues")
			_verifier(_vagues.vague_commencee.is_connected(evenement._sur_vague_commencee), "et les écoutent encore")
	Horloge.imposee = 0
	await _aller("res://scenes/accueil.tscn")
	root.get_node("Sauvegarde").fermer_carte()


func _eteinte_en_essai() -> void:
	print("\n-- Éteinte en essai --")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	_verifier(_horloge != null and _seule != null, "l'horloge et la vague sont posées")
	for id: String in _horloge.reglages["evenements"]:
		var ligne: Dictionary = _horloge.reglages["evenements"][id]
		_verifier(ligne.has_all(["systeme", "priorite", "premier_s", "entre_s", "signes_s", "reste_s"]) and ligne["entre_s"].size() == 2
			and ligne["entre_s"][0] <= ligne["entre_s"][1] and (ligne["signes_s"] >= 5.0 or id in SANS_SIGNES), "ligne « %s » complète, avec ses signes" % id)
	for nom: String in _seule.reglages["intentions"]:
		_verifier(_seule.reglages["intentions"][nom].has_all(["part", "des_la", "troupe", "coups"]), "intention « %s » complète" % nom)
	_verifier(_horloge.pourquoi_arretee() == "essai lancé par un outil", "arrêtée d'office dans un test")
	var avant: float = _horloge.memoire["temps_s"]
	await _secondes(2.0)
	_verifier(_horloge.memoire["temps_s"] == avant, "le temps n'y passe pas")
	Horloge.imposee = 1
	await _secondes(2.0)
	_verifier(_horloge.memoire["temps_s"] >= avant + 1.0, "allumée, il passe (%.1f s)" % (_horloge.memoire["temps_s"] - avant))
	paused = true
	avant = _horloge.memoire["temps_s"]
	for i in 90:
		await process_frame
	_verifier(_horloge.memoire["temps_s"] == avant, "arrêtée par la pause")
	paused = false
	_vagues.lancer(1)
	_verifier(_horloge.pourquoi_arretee() == "essai en cours", "arrêtée pendant une série de /vague")
	_vagues.arreter()
	Horloge.imposee = -1


# Les signes ne se confondent ni avec une tour du dôme, ni avec un feu d'alarme.
func _signes_a_part() -> void:
	print("\n-- Les signes à part --")
	var lire := func(chemin: String) -> Dictionary: return JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/" + chemin))
	var centre := Vector2(_seule.reglages["centre"][0], _seule.reglages["centre"][1])
	var autres: Array = lire.call("ambiance.json")["dome"]["tours"].values().map(func(t: Array) -> Vector2: return Vector2(t[0], t[1]))
	autres += lire.call("lieux_vivants/feux.json")["buchers"].map(func(b: Dictionary) -> Vector2: return Vector2(b["x"], b["z"]))
	for cote: Dictionary in _seule.reglages["cotes"]:
		var ici := Vector2(cote["x"], cote["z"])
		var pres: float = autres.map(func(a: Vector2) -> float: return ici.distance_to(a)).min()
		var ecart: float = autres.filter(func(a: Vector2) -> bool: return a.distance_to(centre) > 40.0).map(
			func(a: Vector2) -> float: return absf(rad_to_deg((ici - centre).angle_to(a - centre)))).min()
		_verifier(pres > 40.0 and ecart > 20.0, "%s : à %.0f m et %.0f° de la tour ou du feu le plus proche" % [cote["nom"], pres, ecart])


func _vient_seule() -> void:
	print("\n-- Une vague vient seule --")
	_horloge.signes_commencent.connect(func(id: String, rang: int) -> void: _vus.append("signes %s %d" % [id, rang]))
	_horloge.est_la.connect(func(id: String, rang: int) -> void: _vus.append("là %s %d" % [id, rang]))
	_placer(DEVANT)
	var ligne: Dictionary = _horloge.reglages["evenements"]["vagues"]
	var attente := _avancer_jusqu_a(func() -> bool: return not _vus.is_empty(), 3000.0)
	_verifier(_vus == ["signes vagues 1"] and absf(attente - (ligne["premier_s"] - ligne["signes_s"])) < 5.0,
		"des signes d'abord, après %.0f s : %s" % [attente, _vus])
	_verifier(_seule.restants() == 3 and _seule._eclaireurs.size() == 2 and not _vagues.en_cours(), "trois à venir, dont deux éclaireurs déjà là")
	_verifier(_seule._signes != null and _seule._signes.is_inside_tree(), "oiseaux, poussière et lueur en place")
	for ennemi in _seule._eclaireurs:
		_verifier(absf(ennemi.global_position.y - _seule.origine().y) < 3.0, "éclaireur au sol, %s" % ennemi.global_position.snappedf(0.1))
		var torche: Node3D = ennemi.get_node_or_null("Torche")
		var haut: float = torche.global_position.y - ennemi.global_position.y if torche != null else -1.0
		_verifier(torche != null and torche.flamme.allumee and haut > 0.4 and haut < 2.5, "sa torche brûle, à %.1f m du sol" % haut)
	var tue: Node = _seule._eclaireurs.keys()[0]
	tue.subir_degats(10000000)
	await _secondes(0.2)
	_verifier(_seule.restants() == 2, "un éclaireur tué manquera à la vague")
	await _secondes(0.6)
	_verifier(not is_instance_valid(tue) or tue.get_node_or_null("Torche") == null, "et sa torche est morte avec lui")
	attente = _avancer_jusqu_a(func() -> bool: return _vus.size() > 1, 300.0)
	_verifier(_vus[-1] == "là vagues 1" and absf(attente - ligne["signes_s"]) < 5.0, "elle arrive %.0f s après" % attente)
	await _secondes(1.0)
	_verifier(_vagues.en_cours() and _vagues.seule and _vagues.ennemis_vivants().size() == 2, "deux ennemis en scène")
	_verifier(not _vagues._titre.visible, "rien d'écrit à l'écran")
	var loin: float = _vagues.ennemis_vivants()[0].global_position.distance_to(_seule._but())
	_placer(LOIN + Vector3(90.0, 0.0, 20.0))  # près d'elle, mais hors de sa vue
	await _secondes(4.0)
	_verifier(_vagues.ennemis_vivants()[0].global_position.distance_to(_seule._but()) < loin - 10.0, "ils marchent vers le château")


func _quitter_au_milieu() -> void:
	print("\n-- Quitter au milieu --")
	_vagues.ennemis_vivants()[0].personnage.definir_pv(roundi(_vagues.ennemis_vivants()[0].pv_max * 0.5))
	await _secondes(1.0)
	var decrire := func(e: Node) -> String: return "%s %.1f" % [e.id_pnj, float(e.personnage.obtenir_pv()) / e.pv_max]
	var avant: Array = _vagues.ennemis_vivants().map(decrire)
	var ou: Array = _vagues.ennemis_vivants().map(func(e: Node3D) -> Vector3: return e.global_position)
	var temps: float = _horloge.memoire["temps_s"]
	await _quitter()
	await _passer_au_siege()
	await _rouvrir()
	var apres: Array = _vagues.ennemis_vivants().map(decrire)
	avant.sort()
	apres.sort()
	_verifier(avant.size() == 2 and avant == apres, "les mêmes, avec leur vie : %s puis %s" % [avant, apres])
	var pres: bool = _vagues.ennemis_vivants().all(func(e: Node3D) -> bool:
		return ou.any(func(p: Vector3) -> bool: return p.distance_to(e.global_position) < 8.0))
	_verifier(pres, "là où ils étaient")
	_verifier(absf(_horloge.memoire["temps_s"] - temps) < 1.0 and _horloge.etat("vagues") == Horloge.LA, "l'horloge reprend au même point")
	await _tuer_la_vague()
	_verifier(not _vagues.en_cours() and _horloge.etat("vagues") == Horloge.ATTENTE, "battue, la suivante se prépare")
	_verifier(_horloge.dans("vagues") > 90.0, "dans %.0f s" % _horloge.dans("vagues"))
	await _secondes(4.0)
	_verifier(not _vagues.en_cours(), "aucune autre ne s'enchaîne")


# Le grand siège reprend les réglages de la carte d'essai, dans sa propre partie.
func _passer_au_siege() -> void:
	var empreinte := FileAccess.get_md5(CHEMIN)
	Horloge.imposee = 1  # elle y tournerait, si elle y était
	Catalogue.choisir_reglages(Cartes.CARTES["grand_siege"]["reglages"])
	root.get_node("Sauvegarde").chemin = CHEMIN_SIEGE
	root.get_node("Sauvegarde").demarrer()
	await _ouvrir("grand_siege")
	await _secondes(3.0)
	_verifier(current_scene.nuit != null, "on est bien au grand siège")
	_verifier(_horloge == null and current_scene.find_child("HorlogeDuMonde", true, false) == null, "aucune horloge du monde au grand siège")
	_verifier(not root.get_node("Sauvegarde").lieux.has("horloge_du_monde"), "ni dans sa partie")
	await _quitter()
	Horloge.imposee = 0
	DirAccess.remove_absolute(CHEMIN_SIEGE)
	_verifier(FileAccess.get_md5(CHEMIN) == empreinte, "la partie de la carte d'essai n'a pas bougé, vague comprise")


func _au_loin() -> void:
	print("\n-- Elle avance sans le héros --")
	_placer(LOIN)
	var cotes := [int(_seule._garde["cote"])]
	var veut := [_seule.intention()]
	var numero: int = _seule.numero()
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.SIGNES, 3000.0)
	cotes.append(int(_seule._garde["cote"]))
	veut.append(_seule.intention())
	_verifier(cotes[0] != cotes[1] and veut[0] != veut[1], "un autre côté, une autre intention : %s, %s" % [cotes, veut])
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.LA, 300.0)
	_avancer_jusqu_a(func() -> bool: return int(_seule._garde["coups"]) >= 1, 200.0)
	await _secondes(0.2)
	_verifier(not _vagues.en_cours() and _vagues.ennemis_vivants().is_empty() and _seule.restants() > 0,
		"aucun ennemi en scène, %d dans la liste" % _seule.restants())
	var portes: Dictionary = root.get_node("Sauvegarde").chateau.get("portes", {})
	_verifier(portes.values().any(func(p: Dictionary) -> bool: return p["coups"] > 0), "les portes fermées à l'alerte, elle en frappe une")
	await _le_heros_peut_rentrer()
	var reste: int = _seule.restants()
	_placer(DEVANT)
	_horloge.avancer(0.5)
	await _secondes(1.0)
	_verifier(_vagues.en_cours() and _vagues.ennemis_vivants().size() == reste and _seule.numero() == numero + 1, "le héros arrive en retard : ils sont %d" % reste)
	_placer(LOIN)
	await _secondes(1.5)
	_verifier(not _vagues.en_cours() and _seule.restants() == reste, "il fuit : elle continue sans lui, à %d" % _seule.restants())
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.ATTENTE, 400.0)
	_verifier(_horloge.etat("vagues") == Horloge.ATTENTE, "puis s'en va d'elle-même")
	var casse: Dictionary = root.get_node("Sauvegarde").chateau.duplicate(true)
	await _quitter()
	await _rouvrir()
	_verifier(root.get_node("Sauvegarde").chateau == casse and not casse.is_empty(), "ce qu'elle a cassé reste cassé")


func _le_heros_peut_rentrer() -> void:
	var grande: Node3D = get_first_node_in_group("chateau_cassable").portes["GrandePorte"]
	await _secondes(1.0)  # les battants finissent de bouger
	_verifier(not grande.ouverte and not grande.est_perce(), "la grande porte est fermée")
	_placer(grande.to_global(Vector3(0.0, 0.3, 2.0)))  # +Z : la rue
	await _secondes(0.3)
	_verifier(grande.a_portee() and grande.clic_droit() and grande.ouverte, "resté dehors, le héros la rouvre")
	await _secondes(1.0)
	_verifier(grande._forme.disabled, "et passe")
	grande.basculer()
	_placer(LOIN)
	await _secondes(1.0)


func _arret_demande() -> void:
	print("\n-- /vague stop --")
	_placer(DEVANT)
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.LA, 6000.0)
	await _secondes(1.0)
	var passe: bool = _seule.intention() == "passer"  # elle ne vient pas : rien à arrêter
	var dit: String = _vagues.commande(PackedStringArray(["stop"]))
	await _secondes(0.3)
	_verifier(not _vagues.en_cours() and _horloge.etat("vagues") == Horloge.ATTENTE and (passe or dit.begins_with("Arrêté : ")),
		"comme /stop, et la suivante se prépare : « %s »" % dit)


func _appeler_pour_un_essai() -> void:
	print("\n-- Appelé pour un essai --")
	_placer(LOIN)
	_verifier(_horloge.appeler("rien_de_tel") != "", "un nom inconnu est refusé")
	_verifier(_horloge.appeler("dragons") != "", "refusé quand l'horloge est éteinte")
	Horloge.imposee = 1
	var prevu: float = _horloge.memoire["evenements"]["dragons"]["quand_s"]
	var refus: String = _horloge.appeler("dragons")
	_verifier(refus == "" and _horloge.etat("dragons") == Horloge.SIGNES, "ses signes commencent tout de suite « %s »" % refus)
	_verifier(_horloge.appeler("vagues") != "", "un deuxième est refusé")
	var dit: String = _vagues.commande(PackedStringArray(["stop"]))
	_verifier(_horloge.etat("dragons") == Horloge.ATTENTE and dit.begins_with("Arrêté : "), "/stop l'arrête : « %s »" % dit)
	_verifier(is_equal_approx(_horloge.memoire["evenements"]["dragons"]["quand_s"], prevu), "sa vraie venue garde son heure")
	_horloge.appeler("dragons", 15.0)
	_verifier(absf(_horloge.dans("dragons") - 15.0) < 1.0, "appelés avec quinze secondes de signes : là dans %.0f s" % _horloge.dans("dragons"))
	_vagues.commande(PackedStringArray(["stop"]))
	_horloge.appeler("dragons")
	_verifier(absf(_horloge.dans("dragons") - float(_horloge.reglages["evenements"]["dragons"]["signes_s"])) < 1.0, "appelés sans rien dire : %.0f s, comme avant" % _horloge.dans("dragons"))
	_vagues.commande(PackedStringArray(["stop"]))
	_seule._garde["intention"] = "porte"  # « éprouver » ou « passer » : un essai choisit celle qui vient
	_horloge.memoire["evenements"]["vagues"]["rang"] = 5
	dit = _vagues.commande(PackedStringArray(["seule"]))
	_verifier(_horloge.etat("vagues") == Horloge.SIGNES and _seule.intention() == "eprouver" and _seule.restants() > 0,
		"/vague seule en annonce une, avec sa troupe : « %s »" % dit)
	_vagues.commande(PackedStringArray(["stop"]))
	_verifier(_horloge.etat("vagues") == Horloge.ATTENTE and _seule._signes == null, "et /vague stop la retire")
	Horloge.imposee = -1
	await _secondes(5.0)
	_verifier(get_first_node_in_group("evenement_manche")._ciel._part < 0.1, "le ciel s'éclaircit")


func _qui_cede() -> void:
	print("\n-- Un seul grand événement à la fois --")
	_placer(LOIN)
	var fiche: Dictionary = _horloge.memoire["evenements"]["dragons"]
	var temps: float = _horloge.memoire["temps_s"]
	fiche["quand_s"] = temps + 300.0
	_horloge.memoire["evenements"]["vagues"]["quand_s"] = temps + 50.0
	_horloge.memoire["repit_s"] = 0.0
	_horloge.avancer(0.5)
	_verifier(_horloge.en_cours() == "", "une vague ne part pas quand les dragons approchent")
	_avancer_jusqu_a(func() -> bool: return _horloge.en_cours() != "", 400.0)
	_verifier(_horloge.en_cours() == "dragons", "les dragons passent d'abord")
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("dragons") == Horloge.LA, 400.0)
	for i in 50:
		_horloge.avancer(0.5)
	_verifier(_horloge.etat("vagues") == Horloge.ATTENTE, "aucune vague pendant qu'ils sont là")


func _jamais_pendant_un_boss() -> void:
	print("\n-- Jamais pendant un boss --")
	var boss := FauxBoss.new()
	current_scene.add_child(boss)
	_verifier(_raison() == "combat de boss", "l'horloge s'arrête : « %s »" % _raison())
	var avant: float = _horloge.memoire["temps_s"]
	Horloge.imposee = 1
	await _secondes(2.0)
	_verifier(_horloge.memoire["temps_s"] == avant, "le temps du monde ne passe plus")
	boss.free()
	await _secondes(1.5)
	_verifier(_horloge.memoire["temps_s"] > avant, "puis il repart")
	Horloge.imposee = -1


func _raison() -> String:
	Horloge.imposee = 1
	var raison: String = _horloge.pourquoi_arretee()
	Horloge.imposee = -1
	return raison


func _dragons_sans_le_heros() -> void:
	print("\n-- Les dragons et les îles viennent sans le héros --")
	var evenement := get_first_node_in_group("evenement_manche")
	await _secondes(1.0)
	var dragon: Node3D = evenement._acteur("dragon_volant")
	var iles: Node3D = evenement._acteur("iles")
	_verifier(evenement.est_la_manche() and not _vagues.en_cours() and dragon.is_visible_in_tree(), "Vorndrak est là, sans aucune vague")
	_verifier(evenement._ciel._part > 0.9, "le ciel est noir")
	for i in 100:
		_horloge.avancer(0.5)
	await _secondes(8.0)
	_verifier(iles.is_visible_in_tree() and iles.position.y > -1.0, "les îles sont montées")
	_verifier(int(evenement.memoire.etat.get("etape", 0)) == 1, "la scène du sorcier attend le héros")
	await _quitter()
	await _rouvrir()
	await _secondes(1.0)
	evenement = get_first_node_in_group("evenement_manche")
	_verifier(_horloge.etat("dragons") == Horloge.LA and evenement.est_la_manche() and evenement._acteur("dragon_volant").is_visible_in_tree(),
		"quitter ne les fait pas éviter")
	_placer(LOIN)
	var avant := ChateauFrappe.bilan(self)
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("dragons") == Horloge.ATTENTE, 1000.0)
	await _secondes(1.0)
	var apres := ChateauFrappe.bilan(self)
	_verifier(apres[2] == avant[2] + 1, "personne n'est venu : un mur de plus est ouvert (%s puis %s)" % [avant, apres])
	_verifier(not evenement.est_la_manche() and evenement._acteur("iles").is_visible_in_tree(), "ils repartent, les îles restent")


# Un squelette relevé par un nécromancien ne rapporte rien, ni en scène, ni quand le héros
# s'est éloigné puis est revenu, ni la partie rouverte.
func _releves_apres_un_aller_retour() -> void:
	print("\n-- Les relevés du nécromancien, après un aller-retour --")
	for intention: String in _seule.reglages["intentions"]:
		_seule.reglages["intentions"][intention]["part"] = 1 if intention == "porte" else 0
	_seule._garde["numero"] = 5
	_seule._garde["intention"] = ""
	_placer(LOIN)
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.LA, 4000.0)
	_verifier(_seule.numero() == 6 and _seule._garde["fiches"].any(func(f: Dictionary) -> bool: return f["id"] == "necromancien"),
		"la vague %d amène un nécromancien" % _seule.numero())
	_placer(DEVANT)
	_horloge.avancer(0.5)
	await _secondes(1.0)
	var lui: Node3D = _vagues.ennemis_vivants().filter(func(e: Node) -> bool: return e.id_pnj == "necromancien")[0]
	for i in 60:  # tout tombe sauf lui : il relève
		await _secondes(0.5)
		if not _les_releves().is_empty():
			break
		if _corps.global_position.distance_to(lui.global_position) > 12.0:  # il ne relève qu'en combat
			_placer(lui.global_position + _seule._vers_le_chateau(lui.global_position) * -8.0 + Vector3.UP * 0.5)
		for ennemi in _vagues.ennemis_vivants():
			if is_instance_valid(ennemi) and ennemi.id_pnj != "necromancien":
				ennemi.subir_degats(10000000)
	await _secondes(1.5)
	var combien := _les_releves().size()
	_verifier(combien > 0, "il en a relevé %d" % combien)
	if combien == 0:
		return
	var decrire := func() -> Array:
		var vies := _les_releves().map(func(e: Node) -> Array: return [e.id_pnj, e.pv_max])
		vies.sort()
		return vies
	var vies: Array = decrire.call()
	_placer(LOIN)
	await _secondes(1.5)
	_verifier(not _vagues.en_cours() and _seule.restants() == combien + 1, "le héros loin, %d dans la liste" % _seule.restants())
	_placer(DEVANT)
	_horloge.avancer(0.5)
	await _secondes(1.5)
	_verifier(_les_releves().size() == combien, "de retour, %d sont encore des relevés" % _les_releves().size())
	var apres: Array = decrire.call()
	_verifier(range(combien).all(func(i: int) -> bool:  # à un point près : l'arrondi
		return i < apres.size() and apres[i][0] == vies[i][0] and absi(apres[i][1] - vies[i][1]) <= 1),
		"avec la même vie au plus : %s puis %s" % [vies, apres])
	await _quitter()
	await _rouvrir()
	await _secondes(1.5)
	_verifier(_les_releves().size() == combien, "la partie rouverte aussi : %d" % _les_releves().size())
	var gains := func() -> Array: return [_joueur.personnage.obtenir_niveau(), _joueur.personnage.obtenir_experience(), _joueur.quetes.vers_dictionnaire()]
	var avant: Array = gains.call()
	var tombes: Array = _vagues.ennemis_vivants().filter(func(e: Node) -> bool: return e.id_pnj != "necromancien")
	for ennemi: Node in tombes:
		ennemi.subir_degats(10000000)
	await _secondes(0.3)
	_verifier(tombes.size() == combien and gains.call() == avant, "%d tombés : ni niveau, ni expérience, ni quête" % tombes.size())
	_verifier(tombes.all(func(e: Variant) -> bool: return not is_instance_valid(e) or e.butin.is_empty()), "ni butin")
	await _tuer_la_vague()


func _les_releves() -> Array:
	return _vagues.ennemis_vivants().filter(func(e: Variant) -> bool:
		return is_instance_valid(e) and e.est_vivant() and e.get_meta("origine", "") == "relevé")


func _partie_d_avant() -> void:
	print("\n-- Une partie d'avant --")
	var or_avant: int = _joueur.inventaire.pieces
	_joueur.vague = 4
	await _quitter()
	var lu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	_verifier(lu["partie"]["lieux"].has("horloge_du_monde"), "l'horloge est bien dans la partie")
	lu["partie"].erase("lieux")
	var fichier := FileAccess.open(CHEMIN, FileAccess.WRITE)
	fichier.store_string(JSON.stringify(lu))
	fichier.close()
	await _rouvrir()
	_verifier(float(_horloge.memoire["temps_s"]) < 2.0 and _joueur.inventaire.pieces == or_avant, "elle se relit, l'horloge part de zéro")
	await _secondes(3.0)
	_verifier(_vagues.numero == 4 and not _vagues.seule, "sa vague en cours reprend au début")
	await _tuer_la_vague()
	await _secondes(4.0)
	_verifier(not _vagues.en_cours(), "et rien ne s'enchaîne après elle")
	var abimee: Dictionary = root.get_node("Sauvegarde").lieux["horloge_du_monde"]["memoire"]
	abimee["evenements"]["vagues"]["etat"] = Horloge.LA
	abimee["evenements"]["vagues"]["garde"].clear()
	abimee["evenements"]["dragons"]["quand_s"] = "bientôt"
	await _quitter()
	await _rouvrir()
	_verifier(_horloge.etat("vagues") == Horloge.ATTENTE and _horloge.dans("dragons") > 0.0, "illisible, elle est oubliée sans rien bloquer")


class FauxBoss extends Node3D:
	func _ready() -> void:
		add_to_group("boss")

	func en_combat() -> bool:
		return true
