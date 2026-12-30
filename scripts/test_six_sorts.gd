extends "res://scripts/test_pouvoirs.gd"
## =============================================================================
## test_six_sorts.gd — Six sorts avec toute arme et toute tenue, l'ulti sur l'arme
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_six_sorts.gd
## Toutes les combinaisons d'équipement au niveau 10, chaque sort lancé pour de vrai,
## la parade de la cuirasse sans bouclier, et ce que devient l'ulti quand on change
## d'arme. La base (la carte, les squelettes) vient de test_pouvoirs.gd.

const Butin := preload("res://scripts/butin.gd")
const ARMES := ["dague_rouillee", "dague", "epee", "hache", "arc", "arbalete", "baton"]
const TENUES := ["cuirasse", "cape_elfe", "robe_magicien"]
const GAUCHES := ["bouclier_rond", "ecu", "anneau_elfique", "livre_magicien", ""]
const COIFFES := ["casque", "couronne_elfe", "chapeau_magicien", ""]
const MELEE := ["coup_simple", "coup_brutal", "geant"]
## Deux au niveau 1 et le coup ultime au niveau 10 : touches 1, 2 et 6.
const DE_L_ARME := {"dague_rouillee": MELEE, "dague": MELEE, "epee": MELEE, "hache": MELEE,
	"arc": ["tir_puissant", "fleche_explosive", "pluie_fleches"], "arbalete": ["tir_rapide", "fleche_explosive", "pluie_fleches"],
	"baton": ["boule_de_feu", "baiser_dragon", "pluie_meteores"]}
## Trois au niveau 1 : touches 3, 4 et 5.
const DE_LA_TENUE := {"cuirasse": ["charge", "lancer_hache", "blocage"], "cape_elfe": ["bond", "pique", "esquive"],
	"robe_magicien": ["teleportation", "tourbillon", "bouclier_magique"]}
const BOUCLIERS := ["bouclier_rond", "ecu"]
const PARADE := "parade"
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")

var _lances := []
var _appliques := []


func _lancer() -> void:
	await _les_autres_cartes()
	await _ouvrir()
	_combat.capacite_lancee.connect(func(capacite: Dictionary) -> void: _lances.append(capacite["id"]))
	_combat.capacite_appliquee.connect(func(capacite: Dictionary) -> void: _appliques.append(capacite["id"]))
	await _toutes_les_combinaisons()
	await _a_chaque_niveau()
	await _sans_tenue_ou_mains_vides()
	await _chaque_sort_part()
	await _la_parade()
	await _la_parade_et_le_bouclier()
	await _la_parade_etourdi()
	await _la_parade_a_l_ecran()
	await _la_parade_sous_les_fleches()
	await _l_ulti_suit_l_arme()
	await _la_jauge_suit_l_arme()
	await _un_ennemi_enorme_compte_moins()
	await _jamais_devant_le_chevalier()
	await _seul_face_a_un_dragon()
	await _la_commande_ulti()
	await _une_partie_d_avant()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _barre() -> Array:
	return _donnees.personnage.sorts.obtenir_barre()


func _au_niveau(niveau: int) -> void:
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": niveau / 5})
	_donnees.personnage.definir_niveau(niveau)
	await _temps(0.05)


# Porte tout cela ("" : rien à cet endroit), par le même chemin que le sac du joueur.
func _s_equiper(pieces: Dictionary) -> void:
	for emplacement: String in pieces:
		var cle: String = pieces[emplacement]
		if cle == "":
			_donnees.desequiper(emplacement)
			continue
		if not _donnees.inventaire.possede(cle):
			_donnees.inventaire.ajouter(cle)
		_donnees.equiper(emplacement, cle)
	_donnees.actualiser_le_style()


# La barre voulue au niveau 10.
func _voulue(arme: String, tenue: String, gauche: String) -> Array:
	var de_l_arme: Array = DE_L_ARME[arme]
	var de_la_tenue: Array = DE_LA_TENUE[tenue].map(func(id: String) -> String:
		return PARADE if id == "blocage" and not gauche in BOUCLIERS else id)
	return [de_l_arme[0], de_l_arme[1], de_la_tenue[0], de_la_tenue[1], de_la_tenue[2], de_l_arme[2]]


func _les_autres_cartes() -> void:
	print("\n-- Les autres cartes gardent leurs sorts --")
	_donnees = root.get_node("Joueur")
	for carte in ["jeu", "essai"]:
		var scene: String = Cartes.CARTES[carte]["scene"]
		change_scene_to_file(scene)
		for i in 900:
			await process_frame
			if current_scene != null and current_scene.scene_file_path == scene:
				break
		await _temps(0.5)
		_donnees.personnage.definir_niveau(8)
		for piece in [["arme", "epee"], ["torse", "cuirasse"]]:
			_donnees.inventaire.ajouter(piece[1])
			_donnees.equiper(piece[0], piece[1])
		_donnees.desequiper("bouclier")
		await _temps(0.2)
		var combat: Node = current_scene.get_node("Player/CombatJoueur")
		_verifier(not Styles.actif() and combat.pouvoirs == null and not _barre().is_empty() and not PARADE in _barre() and not _donnees.personnage.sorts.connait(PARADE),
			"%s : pas de parade %s" % [carte, _barre()])


func _toutes_les_combinaisons() -> void:
	print("\n-- Six sorts différents au niveau 10, quoi qu'on porte --")
	await _au_niveau(10)
	var vues := 0
	var pas_six := []
	var autres := []
	for arme in ARMES:
		for tenue in TENUES:
			for gauche in GAUCHES:
				for coiffe in COIFFES:
					_s_equiper({"arme": arme, "torse": tenue, "bouclier": gauche, "casque": coiffe})
					vues += 1
					var differents := {}
					for id in _barre():
						if id != "":
							differents[id] = true
					if differents.size() != 6:
						pas_six.append("%s, %s, %s, %s : %d" % [arme, tenue, gauche, coiffe, differents.size()])
					if _barre() != _voulue(arme, tenue, gauche):
						autres.append("%s, %s, %s : %s" % [arme, tenue, gauche, _barre()])
	_verifier(vues == 420 and pas_six.is_empty(), "%d combinaisons ; sans leurs six sorts : %d %s" % [vues, pas_six.size(), pas_six.slice(0, 4)])
	_verifier(autres.is_empty(), "l'arme donne les touches 1, 2 et 6, la tenue les touches 3, 4 et 5 ; fautes : %d %s" % [autres.size(), autres.slice(0, 4)])


func _a_chaque_niveau() -> void:
	print("\n-- Cinq sorts dès le niveau 1, le coup ultime au niveau 10 --")
	var fautes := []
	for niveau in range(1, 11):
		await _au_niveau(niveau)
		var voulus := 6 if niveau == 10 else 5
		for arme in ARMES:
			for tenue in TENUES:
				for gauche in ["ecu", ""]:
					_s_equiper({"arme": arme, "torse": tenue, "bouclier": gauche})
					var appris := _barre().filter(func(id: String) -> bool: return id != "").size()
					if appris != voulus or (_barre()[5] != "") != (niveau == 10):
						fautes.append("niveau %d, %s, %s, %s : %d" % [niveau, arme, tenue, gauche, appris])
	_verifier(fautes.is_empty(), "autant de sorts pour tous, à chaque niveau %s" % [fautes.slice(0, 4)])
	var niveaux := {}
	for id in ["coup_simple", "coup_brutal", "charge", "lancer_hache", "blocage", PARADE, "geant", "pluie_fleches", "pluie_meteores", "pique", "tourbillon"]:
		niveaux[id] = Styles.niveau_du_sort(id)
	_verifier(niveaux == {"coup_simple": 1, "coup_brutal": 1, "charge": 1, "lancer_hache": 1, "blocage": 1, PARADE: 1, "geant": 10,
		"pluie_fleches": 10, "pluie_meteores": 10, "pique": 1, "tourbillon": 1}, "le niveau de chacun %s" % [niveaux])
	await _au_niveau(1)
	_donnees.ameliorations.reinitialiser()
	_donnees.personnage.gagner_niveaux(3)
	_verifier(_donnees.ameliorations.choix_dus() == 3, "du niveau 1 au niveau 4 : trois cartes (%d)" % _donnees.ameliorations.choix_dus())
	Catalogue.forcer_systeme("reveil_blanc", false)
	var d_avant := ["coup_brutal", "charge", "lancer_hache", "blocage", "geant"].map(Styles.niveau_du_sort)
	_verifier(d_avant == [2, 4, 6, 8, 10] and Styles.sorts_de("epee", "guerrier", 1) == ["coup_simple", "", "", "", "", ""],
		"sans le réveil, une carte qui reprend ces réglages garde un sort de plus aux niveaux 2, 4, 6, 8 et 10 %s" % [d_avant])
	Catalogue.forcer_systeme("reveil_blanc", true)


func _sans_tenue_ou_mains_vides() -> void:
	print("\n-- Sans tenue, ou les mains vides --")
	await _au_niveau(10)
	var barres := []
	for arme in ["epee", "arc", "baton"]:
		_s_equiper({"arme": arme, "torse": "", "bouclier": ""})
		barres.append(_barre())
	_verifier(barres == [["coup_simple", "coup_brutal", "", "", "", "geant"], ["tir_puissant", "fleche_explosive", "", "", "", "pluie_fleches"],
		["boule_de_feu", "baiser_dragon", "", "", "", "pluie_meteores"]], "sans tenue, les trois sorts de l'arme %s" % [barres])
	_s_equiper({"arme": "", "torse": "cape_elfe"})
	_verifier(_barre() == ["coup_simple", "coup_brutal", "bond", "pique", "esquive", "geant"], "les mains vides frappent comme une arme de mêlée %s" % [_barre()])


# --- Chacun part vraiment --------------------------------------------------------

# Deux solides devant lui, un tout près et un où tombent les météores.
func _planter_les_cibles() -> Array:
	return [await _poser(Vector3(0.0, 0.0, 2.2), 900000), await _poser(Vector3(0.5, 0.0, 8.5), 900000)]


func _chaque_sort_part() -> void:
	print("\n-- Chaque sort de la barre part, avec chaque arme et chaque tenue --")
	await _au_niveau(10)
	for arme in ARMES:
		for tenue in TENUES:
			for gauche in (["ecu", ""] if tenue == "cuirasse" else [""]):
				await _preparer()
				_s_equiper({"arme": arme, "torse": tenue, "bouclier": gauche, "casque": ""})
				var muets := []
				for case in 6:
					var pourquoi := await _essayer(case)
					if pourquoi != "":
						muets.append(pourquoi)
				_verifier(muets.is_empty(), "%s, %s, %s : %s %s" % [arme, tenue, gauche if gauche != "" else "rien en main gauche", ", ".join(_barre()), muets])


# Lance la case comme le fait sa touche. "" si le sort part et fait son effet.
func _essayer(case: int) -> String:
	var id: String = _barre()[case]
	if id == "":
		return "touche %d vide" % (case + 1)
	await _preparer()
	var cibles := await _planter_les_cibles()
	var capacite := Catalogue.obtenir_capacite(id)
	_combat._charges = 4
	_pouvoirs.remplir_la_jauge()
	_lances.clear()
	_appliques.clear()
	var depart := _joueur.global_position
	if not _combat.lancer_case(case):
		return "%s refusé" % id
	for i in 150:
		if id in _appliques or _combat.bouclier_leve():
			break
		await physics_frame
	if not id in _lances:
		return "%s jamais parti" % id
	var fait := true
	match str(capacite["effet"]):
		"blocage":
			fait = _combat.bouclier_leve() and _combat._blocage["id"] == id
		"bond":
			fait = _pouvoirs.en_bond()
			await _temps(0.1)  # l'élan part à l'image suivante
		"teleportation":
			fait = _joueur.global_position.distance_to(depart) > 5.0
		"esquive", "bulle":
			fait = _pouvoirs.protege()
		"tourbillon":
			await _temps(1.5)
			fait = cibles[1].global_position.distance_to(_joueur.global_position) < 4.0
		"geant":
			await _temps(0.6)
			fait = _joueur.get_node("Knight").scale.x > 1.7
		_:
			for i in 240:  # la mèche de la flèche explosive dure 3 s
				if cibles.any(func(e: Node) -> bool: return _perdu(e) > 0):
					break
				await physics_frame
			fait = cibles.any(func(e: Node) -> bool: return _perdu(e) > 0)
	if capacite.get("ultime", false) and _pouvoirs.ultime_en_cours() != id:
		fait = false
	return "" if fait else "%s sans effet" % id


# --- La parade ---------------------------------------------------------------------

func _pv() -> int:
	return _donnees.personnage.obtenir_pv()


# Cuirasse, cette arme, cette main gauche, en pleine forme, tout est prêt.
func _se_mettre_en_garde(arme: String, gauche := "") -> void:
	_s_equiper({"arme": arme, "torse": "cuirasse", "bouclier": gauche, "casque": ""})
	await _preparer()


func _garde_montree() -> bool:
	return not _joueur.get_node("Knight").find_children("BouclierDeGarde", "BoneAttachment3D", true, false).is_empty()


func _la_parade() -> void:
	print("\n-- La parade : cuirasse sans bouclier, avec toutes les armes --")
	await _au_niveau(10)
	var bouclier := Catalogue.obtenir_capacite("blocage")
	var parade := Catalogue.obtenir_capacite(PARADE)
	_verifier(parade.get("nom") == "Parade" and parade.get("duree_blocage") == 2.0 and bouclier["duree_blocage"] == 4.0
		and parade.get("cout_mana") == bouclier["cout_mana"] and parade.get("delai_recharge") == bouclier["delai_recharge"], "2 s au lieu de 4, même coût et même recharge")
	if parade.is_empty():
		return
	var fautes := []
	for arme in ARMES:
		for gauche in ["", "anneau_elfique", "livre_magicien"]:
			await _se_mettre_en_garde(arme, gauche)
			var pv := _pv()
			var mana: int = _donnees.personnage.obtenir_mana()
			var parti: bool = _combat.lancer_case(4)
			var paye: int = mana - _donnees.personnage.obtenir_mana()
			_combat.recevoir_degats(500)
			_combat.tuer(false, "essai")
			var pose := String(_joueur.get_node("AnimationPlayer").current_animation)
			var images := 0
			while _combat.bouclier_leve() and images < 600:
				_combat.recevoir_degats(1)
				await physics_frame
				images += 1
			var intact := _pv() >= pv
			_combat.recevoir_degats(500)
			if not parti or paye != bouclier["cout_mana"] or not intact or _pv() >= pv or absi(images - 120) > 2 or _garde_montree() \
					or pose != "combat/" + str(parade["animation"]) or absf(_combat.recharge_restante(PARADE) - (30.6 if gauche == "anneau_elfique" else 36.0)) > 0.1:
				fautes.append("%s, %s : parti %s, %d mana, intact %s, %d images, « %s », recharge %.1f" % [arme, gauche, parti, paye, intact, images, pose, _combat.recharge_restante(PARADE)])
	_verifier(fautes.is_empty(), "rien ne passe pendant 2 s, sans montrer de bouclier, puis 36 s de recharge, 30,6 avec l'anneau blanc %s" % [fautes.slice(0, 3)])

	# Le mur de feu : la règle du bouclier levé, rien de plus.
	var morts := []
	for gauche in ["ecu", ""]:
		await _se_mettre_en_garde("epee", gauche)
		_combat.lancer_case(4)
		var garde: bool = _combat.bouclier_leve()
		_combat.tuer(true, "mur de feu")
		morts.append([garde, _donnees.personnage.est_vivant()])
		await _revenir()
	_verifier(morts == [[true, false], [true, false]], "le mur de feu tue malgré la parade, comme malgré le bouclier %s" % [morts])


# Après une mort, le héros est de retour et peut jouer.
func _revenir() -> void:
	await _temps(1.0)
	for i in 1800:
		await process_frame
		var fin = current_scene.get_node("Vagues")._ecran
		if fin != null and fin.est_ouvert():
			fin._fermer()
		if _donnees.personnage.est_vivant() and not _joueur.get_node("RetourAuSpawn").en_cours():
			break
	await _au_niveau(10)


func _la_parade_et_le_bouclier() -> void:
	print("\n-- Une seule protection, bouclier ôté ou remis --")
	var case: Node = current_scene.get_node("Hud").emplacements_sorts[4]
	var suites := {
		"parade, puis bouclier": ["", "ecu"],
		"bouclier, puis parade": ["ecu", ""],
		"bouclier, ôté, remis": ["ecu", "", "ecu"],
		"parade, bouclier mis puis ôté": ["", "ecu", ""],
	}
	for nom: String in suites:
		await _se_mettre_en_garde("epee", suites[nom][0])
		var premiere: bool = _combat.lancer_case(4)
		await _temps(0.3)
		var secondes := []
		for gauche: String in suites[nom].slice(1):
			_s_equiper({"bouclier": gauche})
			await _temps(0.1)
			secondes.append(_combat.bouclier_leve() or _combat.lancer_case(4))
		var reste: float = _combat.recharge_restante(_barre()[4])
		var montre := float(case.sort_actuel.get("temps_recharge_restant", 0.0))
		_verifier(premiere and not true in secondes and reste > 35.0 and absf(montre - reste) < 0.1,
			"%s : la garde finit et la recharge court (%.1f s, %.1f à l'écran) %s" % [nom, reste, montre, secondes])
	await _se_mettre_en_garde("epee")
	_combat.lancer_case(4)
	await _temps(0.3)
	_s_equiper({"arme": "hache"})
	await _temps(0.3)
	_verifier(_combat.bouclier_leve(), "changer d'arme ne casse pas la parade")
	await _preparer()
	_combat.lancer_case(4)
	_combat.interrompre()
	_combat._recharges["blocage"] = 0.0
	_combat._recharges[PARADE] = 0.0
	_verifier(_combat.lancer_case(4), "la recharge finie, elle repart")


func _la_parade_etourdi() -> void:
	print("\n-- Étourdi, la parade part et relève --")
	for arme in ["epee", "arc", "arbalete", "baton"]:
		await _se_mettre_en_garde(arme)
		Etourdissement.appliquer(_joueur, 3.0)
		await _temps(0.3)
		var etourdi := Etourdissement.est_etourdi(_joueur)
		var autres := [0, 1, 2, 3, 5].filter(func(i: int) -> bool: return _combat.lancer_case(i))
		_verifier(etourdi and autres.is_empty() and _combat.lancer_case(4) and _combat.bouclier_leve() and not Etourdissement.est_etourdi(_joueur),
			"%s : elle seule, et il est debout %s" % [arme, autres])

	# C'est le sort qui sauve, pas sa place : un autre sort mis sur la touche 5 reste bloqué.
	var passes := []
	for id: String in Catalogue.lister_capacites().map(func(c: Dictionary) -> String: return c["id"]):
		await _se_mettre_en_garde("epee")
		_combat._charges = 4
		_pouvoirs.remplir_la_jauge()
		var barre := _barre().map(func(autre: String) -> String: return "" if autre == id else autre)
		barre[4] = id
		_donnees.personnage.sorts.remplacer(barre)
		Etourdissement.appliquer(_joueur, 3.0)
		if _combat.lancer_case(4):
			passes.append(id)
		_combat.interrompre()
		Etourdissement.lever(_joueur)
	passes.sort()
	_verifier(passes == ["blocage", "bouclier_magique", "esquive", PARADE], "sur la touche 5, étourdi, seuls partent les sorts de survie %s" % [passes])
	_donnees.actualiser_le_style()


func _la_parade_a_l_ecran() -> void:
	print("\n-- Ce que l'écran dit --")
	await _se_mettre_en_garde("epee")
	var hud: Node = current_scene.get_node("Hud")
	var lignes: PackedStringArray = hud.emplacements_sorts[4]._get_tooltip(Vector2.ZERO).split("\n")
	_verifier(lignes[0] == "Parade" and "2 s" in "".join(lignes.slice(1, 2)) and "Coût : 10 mana" in lignes and "Recharge : 38 s" in lignes, "info-bulle de la parade : %s" % [lignes])
	var icones := {}
	for capacite in Catalogue.lister_capacites():
		if capacite["id"] != PARADE:
			icones[capacite.get("icone", "")] = true
	var la_sienne := str(Catalogue.obtenir_capacite(PARADE).get("icone", ""))
	_verifier(ResourceLoader.exists(la_sienne) and not icones.has(la_sienne), "son icône n'est celle d'aucun autre sort : %s" % la_sienne)
	var fournisseur: RefCounted = load("res://scripts/fournisseur_donnees_personnage_joueur.gd").new(_donnees)
	var ecu: String = "\n".join(fournisseur._effets(Catalogue.obtenir_objet("ecu")))
	_verifier("touche 5" in ecu and "4 s" in ecu and "2 s" in ecu, "le bouclier dit ce qu'il apporte de plus : %s" % ecu.replace("\n", " / "))
	var cuirasse := Styles.ses_sorts(Catalogue.obtenir_objet("cuirasse"))
	_verifier(cuirasse == "Niveau 1 : Charge, Lancer de hache, Lever de bouclier (Parade sans bouclier).", "la cuirasse : %s" % cuirasse)
	_verifier(Styles.ses_sorts(Catalogue.obtenir_objet("baton")) == "Niveau 1 : Boule de feu, Baiser de dragon. Niveau 10 : Pluie de météores.", "le bâton : %s" % Styles.ses_sorts(Catalogue.obtenir_objet("baton")))

	# La pose se voit pendant la garde, et pas après.
	var arbre: Node = _joueur.get_node("ArbreAnimation")
	_combat.lancer_case(4)
	await _temps(0.2)
	var pose := String(arbre.tree_root.get_node("clip_garde").animation)
	var tenue: float = arbre.get("parameters/garde/blend_amount")
	await _temps(2.0)
	_verifier(pose == "vie/" + str(Catalogue.obtenir_capacite(PARADE)["animation"]) and tenue == 1.0 and arbre.get("parameters/garde/blend_amount") == 0.0, "sa pose : « %s »" % pose)
	await _se_mettre_en_garde("epee", "ecu")
	_combat.lancer_case(4)
	await _temps(0.2)
	_verifier(String(arbre.tree_root.get_node("clip_garde").animation) == "vie/Blocking" and _garde_montree() == false, "avec un bouclier, celle d'avant")


# Les flèches de l'ulti partent toutes seules : la garde tient quand même.
func _la_parade_sous_les_fleches() -> void:
	print("\n-- Parer pendant la pluie de flèches --")
	await _se_mettre_en_garde("arc")
	await _poser(Vector3(0.0, 0.0, 9.0), 900000)
	_pouvoirs.remplir_la_jauge()
	_combat.lancer_case(5)
	await _temps(0.5)
	var tirees: int = _pouvoirs.ultimes._rang
	_combat.lancer_case(4)
	var poses := {}
	for i in 60:
		await physics_frame
		poses[String(_joueur.get_node("AnimationPlayer").current_animation)] = true
	_verifier(_combat.bouclier_leve() and _pouvoirs.ultimes._rang > tirees and poses.size() == 1, "les flèches continuent, le geste reste celui de la parade %s" % [poses.keys()])


# --- L'ulti et sa jauge ---------------------------------------------------------------

func _l_ulti_suit_l_arme() -> void:
	print("\n-- Changer d'arme : l'ulti et la jauge --")
	await _au_niveau(10)
	var jauges := {}
	for cas in [["epee", "hache"], ["dague_rouillee", "epee"], ["arc", "arbalete"], ["epee", "arc"], ["arc", "baton"], ["baton", "epee"], ["arc", ""]]:
		_s_equiper({"arme": cas[0], "torse": "cape_elfe", "bouclier": ""})
		await _preparer()
		_pouvoirs.remplir_la_jauge()
		_s_equiper({"arme": cas[1]})
		await _temps(0.1)
		jauges["%s, %s" % cas] = _pouvoirs.jauge
	_verifier(jauges == {"epee, hache": 1.0, "dague_rouillee, epee": 1.0, "arc, arbalete": 1.0, "epee, arc": 0.0, "arc, baton": 0.0, "baton, epee": 0.0, "arc, ": 0.0},
		"même ulti : la jauge reste ; un autre : elle se vide, comme en changeant de tenue %s" % [jauges])

	var pendant := []
	for cas in [["epee", "hache", "geant"], ["epee", "baton", ""], ["arc", "arbalete", "pluie_fleches"], ["arc", "epee", ""], ["baton", "arc", ""]]:
		_s_equiper({"arme": cas[0], "torse": "robe_magicien"})
		await _preparer()
		_pouvoirs.remplir_la_jauge()
		_combat.lancer_case(5)
		await _temps(0.6)
		var parti: bool = _pouvoirs.ultime_en_cours() != ""
		_s_equiper({"arme": cas[1]})
		await _temps(0.6)
		var grand: bool = _joueur.get_node("Knight").scale.x > 1.5
		if not parti or _pouvoirs.ultime_en_cours() != cas[2] or grand != (cas[2] == "geant") or _pouvoirs.jauge != 0.0 \
				or cas[2] == "" and (not _pouvoirs.ultimes._zone.is_empty() or _pouvoirs.ultimes.has_node("CielRouge") or _combat.regard_tenu != Vector3.ZERO):
			pendant.append("%s vers %s : « %s »" % [cas[0], cas[1], _pouvoirs.ultime_en_cours()])
	_verifier(pendant.is_empty(), "en plein ulti : il continue si l'arme a le même, sinon il s'arrête et tout s'efface %s" % [pendant])

	_s_equiper({"arme": "baton", "torse": "robe_magicien"})
	await _preparer()
	_combat.lancer_case(4)
	await _temps(0.2)
	_s_equiper({"arme": "epee"})
	await _temps(0.1)
	_verifier(_pouvoirs.protege(), "la bulle, qui vient de la robe, reste")
	await _preparer()
	_pouvoirs.remplir_la_jauge()
	_s_equiper({"torse": "cape_elfe"})
	await _temps(0.1)
	_verifier(_pouvoirs.jauge == 0.0, "changer de tenue vide toujours la jauge")

	print("  les cartes suivent leur ulti")
	_donnees.ameliorations.charger_dictionnaire({"acquises": {"duree_geant": 1, "duree_fleches": 1, "nombre_meteores": 1}, "paliers_choisis": 2})
	var durees := []
	for arme in ["epee", "arc", "baton"]:
		_s_equiper({"arme": arme, "torse": "cuirasse"})
		await _preparer()
		_pouvoirs.remplir_la_jauge()
		_combat.lancer_case(5)
		await _temps(0.05)
		durees.append(int(_pouvoirs.ultimes._capacite["nombre"]) if arme == "baton" else roundi(_pouvoirs.ultimes.temps().y))
	_verifier(durees == [23, 9, 19], "Géant 23 s, flèches 9 s, 19 météores, avec la même cuirasse %s" % [durees])
	await _au_niveau(10)


func _la_jauge_suit_l_arme() -> void:
	print("\n-- L'ulti se charge selon l'arme, avec toute tenue --")
	await _au_niveau(10)
	var fautes := []
	for tenue: String in TENUES + [""]:
		for arme: String in ARMES:
			_s_equiper({"arme": arme, "torse": tenue, "bouclier": ""})
			await _preparer()
			for i in 5:
				await _poser(Vector3(cos(i * 1.2) * 5.0, 0.0, sin(i * 1.2) * 5.0))
			await _temps(0.5)
			var foule: float = _pouvoirs.jauge
			_pouvoirs._vider_la_jauge()
			_ennemis[0].subir_degats(2500)
			var blessures := snappedf(_pouvoirs.jauge, 0.001)
			if DE_L_ARME[arme] == MELEE and (foule < 0.01 or blessures != 0.0) or DE_L_ARME[arme] != MELEE and (foule != 0.0 or blessures != 0.025):
				fautes.append("%s, %s : foule %.3f, dégâts %.3f" % [arme, tenue, foule, blessures])
	_verifier(fautes.is_empty(), "épée, hache et dague : la foule ; arc, arbalète et bâton : les dégâts %s" % [fautes.slice(0, 5)])


# Ce que rapportent les mêmes dégâts, sur un ennemi de cette vie et de cette famille.
func _gain(vie: int, degats: int, famille: String) -> float:
	_pouvoirs._vider_la_jauge()
	_pouvoirs._vies[-1] = Vector2i(vie, vie)
	_pouvoirs._sur_pv_ennemi(vie - degats, vie, -1, famille)
	return _pouvoirs.jauge + _pouvoirs._en_retard


func _un_ennemi_enorme_compte_moins() -> void:
	print("\n-- La vie d'un ennemi énorme ne ralentit pas l'ulti sans fin --")
	var fautes := []
	var gains := {}
	for niveau in [1, 10, 20]:
		await _au_niveau(niveau)
		for arme in ["arc", "baton"]:
			_s_equiper({"arme": arme, "torse": "", "bouclier": ""})
			var cethiel: int = VieSelonNiveau.vie_du_final(_joueur, "cethiel")
			var coup := cethiel / 1000
			var gain := _gain(cethiel, coup, "dragon")
			gains["%s, niveau %d" % [arme, niveau]] = snappedf(gain, 0.0001)
			# Aux vagues 30 à 70, il a jusqu'à 4,5 fois plus de vie.
			if gain < 0.005 or absf(gain - _gain(roundi(cethiel * 4.5), coup, "dragon")) > 0.0001:
				fautes.append("%s, niveau %d, Cethiel : %.4f puis %.4f" % [arme, niveau, gain, _gain(roundi(cethiel * 4.5), coup, "dragon")])
			# Les autres comptent en part de leur vie, comme avant.
			var vie_gardien := VieSelonNiveau.vie_pour(_joueur, 10.0, "")
			for cas in [[VieSelonNiveau.vie_du_final(_joueur, "dragon"), "dragon", 3.0], [vie_gardien, "gardien", 0.6], [vie_gardien * 3, "gardien", 0.6], [vie_gardien * 100, "gardien", 0.6], [1500, "squelette", 0.05], [1500000, "squelette", 0.05]]:
				if absf(_gain(cas[0], cas[0] / 10, cas[1]) - cas[2] / 10.0) > 0.001 or _pouvoirs._en_retard > 0.0:
					fautes.append("%s, niveau %d, %s : %.4f" % [arme, niveau, cas[1], _gain(cas[0], cas[0] / 10, cas[1])])
	_pouvoirs._vies.erase(-1)
	_pouvoirs._vider_la_jauge()
	_verifier(fautes.is_empty() and is_equal_approx(gains["arc, niveau 1"], gains["arc, niveau 20"]), "Cethiel à toutes les vagues ; dragon vert, gardiens et squelettes de toute vie comme avant %s %s" % [gains, fautes.slice(0, 5)])


# Cent fois plus de dégâts qu'il n'en faut, à chaque image : le temps minimal tient bon.
func _jamais_devant_le_chevalier() -> void:
	print("\n-- Contre un boss énorme, aucune force ne fait passer l'elfe ou le magicien devant --")
	await _au_niveau(10)
	var cethiel: int = VieSelonNiveau.vie_du_final(_joueur, "cethiel")
	var temps := {}
	for arme in ["arc", "arbalete", "baton"]:
		for couleur in ["commun", "peu_commun", "rare", "epique", "legendaire"]:
			for anneau in ["", "anneau_elfique:legendaire"]:
				_s_equiper({"arme": Butin.cle(arme, couleur), "torse": "cape_elfe", "bouclier": anneau})
				await _temps(0.1)
				_pouvoirs._vider_la_jauge()
				var images := 0
				while _pouvoirs.jauge < 1.0 and images < 6000:
					_pouvoirs._vies[-1] = Vector2i(cethiel, cethiel)
					_pouvoirs._sur_pv_ennemi(0, cethiel, -1, "dragon")
					_pouvoirs._verser_le_retard(1.0 / 60.0)  # une image, sans l'attendre
					images += 1
				temps.get_or_add([couleur, anneau != ""], []).append(snappedf(images / 60.0, 0.1))
	var voulus := {["commun", false]: 55.0, ["peu_commun", false]: 54.0, ["rare", false]: 52.0, ["epique", false]: 50.0, ["legendaire", false]: 40.0,
		["commun", true]: 38.5, ["peu_commun", true]: 37.8, ["rare", true]: 36.4, ["epique", true]: 35.0, ["legendaire", true]: 28.0}
	_verifier(voulus.keys().all(func(cas: Array) -> bool: return temps[cas].all(func(t: float) -> bool: return absf(t - voulus[cas]) < 0.3)), "arc, arbalète et bâton, avec la cape, sans puis avec l'anneau orange %s" % [temps])

	# Le retard ne dure pas : le combat fini, elle s'arrête vite. Vidée, elle repart de rien.
	_s_equiper({"arme": "arc", "torse": "cape_elfe", "bouclier": ""})
	await _temps(0.1)
	_pouvoirs._vider_la_jauge()
	_pouvoirs._vies[-1] = Vector2i(cethiel, cethiel)
	_pouvoirs._sur_pv_ennemi(0, cethiel, -1, "dragon")
	await _temps(12.0)
	_verifier(is_equal_approx(_pouvoirs.jauge, 0.15), "un seul coup énorme : 15 %% de la jauge au plus (%.3f)" % _pouvoirs.jauge)
	_pouvoirs._vies[-1] = Vector2i(cethiel, cethiel)
	_pouvoirs._sur_pv_ennemi(0, cethiel, -1, "dragon")
	_pouvoirs._vider_la_jauge()
	await _temps(1.0)
	_verifier(_pouvoirs.jauge == 0.0, "vidée, rien n'arrive en retard")
	_pouvoirs._vies.erase(-1)


# Sa première touche tenue contre un dragon qui ne bouge pas : le temps qu'il faut pour
# remplir la jauge, compté du premier gain au dernier. Les deux dragons du combat final.
func _seul_face_a_un_dragon() -> void:
	print("\n-- Seul face à un dragon, la jauge finit par se remplir --")
	await _au_niveau(10)
	await get_first_node_in_group("evenement_manche")._presenter("boss", true)
	await _temps(1.0)
	var boss: Node3D = get_first_node_in_group("boss")
	for quoi in ["set_physics_process", "set_process"]:
		boss.propagate_call(quoi, [false])
	_donnees.personnage.invulnerable = true
	var jamais := []
	for dragon in ["cethiel", "dragon"]:
		var vie := VieSelonNiveau.vie_du_final(_joueur, dragon)
		boss.pv_max = vie
		boss.personnage.definir_pv_max(vie)
		print("  %s, %d points de vie" % [dragon, vie])
		for tenue: String in TENUES + [""]:
			var lus: PackedStringArray = []
			for arme: String in ARMES:
				_s_equiper({"arme": arme, "torse": tenue, "bouclier": ""})
				var secondes := await _temps_de_la_jauge(boss, 9.0)
				lus.append("%s %s" % [arme, "jamais" if secondes == INF else "%.0f s" % secondes])
				if secondes == INF:
					jamais.append("%s, %s" % [arme, tenue])
			print("    %s : %s" % [tenue if tenue != "" else "sans tenue", ", ".join(lus)])
	_verifier(jamais.is_empty(), "les 28 couples d'arme et de tenue ; jamais : %s" % [jamais])
	# Classes complètes, avec tous leurs sorts : chevalier, elfe à l'arc, à l'arbalète, magicien.
	# « ile » : le dragon vert posé sur l'île aura 60 000 points de vie au niveau 1.
	# L'elfe, arme blanche : la flèche explosive et le piqué, faits pour la foule, valent un peu
	# moins sur un dragon seul que le tir multiple et le coup de dague (62 et 58 s contre
	# Cethiel). C'est voulu.
	var orange := "anneau_elfique:legendaire"
	for cas in [["cethiel", "commun", "", [31.0, 72.0, 71.0, 58.0]], ["cethiel", "epique", "", [31.0, 50.0, 50.0, 50.0]], ["cethiel", "legendaire", "", [31.0, 40.0, 40.0, 40.0]], ["cethiel", "legendaire", orange, [22.0, 28.0, 28.0, 30.0]],
			["ile", "legendaire", "", [31.0, 40.0, 40.0, 40.0]], ["dragon", "commun", "", [31.0, 18.5, 19.0, 16.5]]]:
		var vie: int = _donnees.personnage.degats_au_niveau(60000) if cas[0] == "ile" else VieSelonNiveau.vie_du_final(_joueur, cas[0])
		boss.pv_max = vie
		boss.personnage.definir_pv_max(vie)
		var lus := []
		for classe in [["epee", "cuirasse"], ["arc", "cape_elfe"], ["arbalete", "cape_elfe"], ["baton", "robe_magicien"]]:
			_s_equiper({"arme": Butin.cle(classe[0], cas[1]), "torse": classe[1], "bouclier": cas[2]})
			lus.append(snappedf(await _temps_de_la_jauge(boss, 45.0 if cas[1] == "commun" else 25.0, true), 0.1))
		_verifier(range(4).all(func(i: int) -> bool: return absf(lus[i] - cas[3][i]) < 0.15 * cas[3][i]) and (cas[0] == "dragon" or lus[0] < lus.slice(1).min()),
			"%s, arme %s%s : chevalier, arc, arbalète et bâton en %s s (voulu : %s)" % [cas[0], cas[1], ", anneau orange" if cas[2] != "" else "", lus, cas[3]])
	_s_equiper({"arme": "arc", "torse": "cuirasse"})
	await _temps_de_la_jauge(boss, 90.0)
	await _temps(1.0)  # la fin du tir en cours
	_verifier(_pouvoirs.jauge == 1.0 and _combat.lancer("pluie_fleches"), "cuirasse et arc, jusqu'au bout : l'ulti part (%.2f)" % _pouvoirs.jauge)
	_pouvoirs.tout_arreter()
	_donnees.personnage.invulnerable = false


# [param sorts] : aussi ses autres sorts qui blessent, dès qu'ils sont prêts.
func _temps_de_la_jauge(boss: Node3D, secondes: float, sorts := false) -> float:
	await _preparer()
	boss.personnage.definir_pv(boss.pv_max)
	_joueur.global_position = boss.global_position + Vector3(0.0, 0.5, -7.5)
	_joueur.get_node("Ciblage").choisir(boss)
	await _temps(0.3)
	_pouvoirs._vider_la_jauge()
	var gains := []
	for image in roundi(secondes * 60.0):
		var avant: float = _pouvoirs.jauge
		if boss.personnage.obtenir_pv() < boss.pv_max / 2:  # il ne meurt pas en pleine mesure
			boss.personnage.definir_pv(boss.pv_max)
		for case in [1, 2, 3] if sorts else []:
			if Catalogue.obtenir_capacite(_barre()[case]).has("degats"):
				_combat.lancer_case(case)
		_combat.lancer_case(0)
		await physics_frame
		if _pouvoirs.jauge > avant:
			gains.append([image / 60.0, _pouvoirs.jauge])
		if _pouvoirs.jauge >= 1.0:
			break
	if gains.size() < 2:
		return INF
	return (1.0 - gains[0][1]) * (gains[-1][0] - gains[0][0]) / (gains[-1][1] - gains[0][1]) + gains[0][0]


func _la_commande_ulti() -> void:
	print("\n-- /ulti et /style --")
	var executer: Callable = load("res://scripts/commandes_terminal.gd").executer
	await _au_niveau(10)
	_s_equiper({"arme": "arc", "torse": "", "bouclier": ""})
	await _preparer()
	var sans_tenue: String = executer.call("/ulti")
	_verifier(_pouvoirs.jauge == 1.0 and "touche 6" in sans_tenue, "sans tenue aussi : « %s »" % sans_tenue)
	var barres := []
	for style in ["guerrier", "elfe", "mage"]:
		executer.call("/style " + style)
		await _temps(0.1)
		barres.append(_barre())
	_verifier(barres == [_voulue("epee", "cuirasse", "ecu"), _voulue("arc", "cape_elfe", ""), _voulue("baton", "robe_magicien", "")], "/style donne la classe complète, ses six sorts d'avant")


# --- Une partie enregistrée avant ce changement ----------------------------------------

func _une_partie_d_avant() -> void:
	print("\n-- Reprendre une partie d'avant --")
	await _au_niveau(10)
	var resultats := {}
	for gauche in ["ecu", ""]:
		_s_equiper({"arme": "arc", "torse": "cuirasse", "bouclier": gauche, "casque": "casque"})
		await _temps(0.1)
		var avant := ["tir_puissant", "tir_multiple", "charge", "coup_dague", "blocage" if gauche == "ecu" else "", "geant"]
		var partie: Dictionary = _donnees.vers_dictionnaire().duplicate(true)
		partie["personnage"]["sorts"] = {"connus": avant.filter(func(id: String) -> bool: return id != ""), "barre": avant}
		partie["style"]["sorts_vus"] = ["tir_puissant", "tir_multiple", "charge", "coup_dague", "blocage", "geant"]
		# Comme avant les couleurs, sans rien du nouveau format : ses cartes s'ajouteraient.
		partie["ameliorations"] = {"acquises": {"duree_geant": 1, "vie": 1}, "paliers_choisis": 2, "offerts": 0, "tirage": []}
		var annonces := []
		var noter := func(nouveaux: Array) -> void: annonces.append_array(nouveaux)
		_donnees.sorts_nouveaux.connect(noter)
		for tour in 2:
			_donnees.charger_dictionnaire(JSON.parse_string(JSON.stringify(partie)))
			await _temps(0.2)
			partie = _donnees.vers_dictionnaire().duplicate(true)
		_donnees.sorts_nouveaux.disconnect(noter)
		resultats[gauche] = [_barre() == _voulue("arc", "cuirasse", gauche), annonces, _donnees.ameliorations.nombre("duree_geant"),
			_donnees.personnage.obtenir_niveau(), _donnees.personnage.equipement.obtenir("arme")]
	_verifier(resultats == {"ecu": [true, ["fleche_explosive", "lancer_hache", "pluie_fleches"], 1, 10, "arc"], "": [true, ["fleche_explosive", "lancer_hache", PARADE, "pluie_fleches"], 1, 10, "arc"]},
		"les nouveaux sorts sont là, annoncés une fois, la carte du Géant gardée %s" % [resultats])
