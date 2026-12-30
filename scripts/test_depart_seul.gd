extends SceneTree
## =============================================================================
## test_depart_seul.gd — La vague qui part sans Luthien, et les cadeaux qui attendent
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_depart_seul.gd
## Un coin ouvert laisse 2 minutes, puis la vague suivante part, où que soit le héros. Le
## vrai dialogue, la vraie quête, la vraie récompense. Le temps du coin est avancé à la main.

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const LOIN := Vector3(0.0, 1.0, 200.0)

var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D
var _vagues: Node
var _epreuves: Node
var _luthien: Node3D
var _dialogue: Node
var _choix: Node
var _alertes := []
var _experience := 0
var _increvable := true


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	await _ouvrir_la_carte()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	await _a_deux_minutes()
	await _deux_cadeaux()
	await _pendant_un_dialogue()
	await _pendant_une_carte()
	await _luthien_atteinte()
	await _lancee_plus_tot()
	await _sans_coin()
	await _la_commande()
	_dans_la_partie()
	await _heros_tombe()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------

func _ouvrir_la_carte() -> void:
	change_scene_to_file(Cartes.CARTES["jeanzantest"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.has_node("Vagues"):
			break
	_joueur = root.get_node("Joueur")
	_corps = current_scene.get_node("Player")
	_vagues = current_scene.get_node("Vagues")
	_epreuves = _vagues.get_node("Epreuves")
	_luthien = current_scene.get_node("Pnjs/Maelle")
	_dialogue = current_scene.get_node("Dialogue")
	_choix = current_scene.get_node("EcranChoix")
	_epreuves.alerte.connect(func(rang: int) -> void: _alertes.append(rang))
	_joueur.personnage.experience_gagnee.connect(func(montant: int) -> void: _experience += montant)
	for i in 1200:
		await physics_frame
		if _vagues._navigation.est_prete():
			break
		OS.delay_msec(10)  # calculée en tâche de fond, en temps réel


func _secondes(s: float) -> void:
	for i in ceili(s * 60.0):
		if _increvable and _joueur.personnage.est_vivant():
			_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
		await physics_frame


func _poser(ou: Vector3) -> void:
	_corps.global_position = ou
	_corps.velocity = Vector3.ZERO
	_corps.reset_physics_interpolation()


func _parler() -> void:
	_poser(_luthien.global_position + Vector3(-2.0, 0.5, 0.0))
	await _secondes(0.2)
	_dialogue._ouvrir(_luthien)
	await process_frame


func _vider_la_vague(limite := 90.0) -> void:
	var secondes := 0.0
	while _vagues.en_cours() and secondes < limite:
		for ennemi in _vagues.ennemis_vivants():
			ennemi.coup_subi = Callable()
			ennemi.subir_degats(ennemi.personnage.obtenir_pv())
		await _secondes(0.25)
		secondes += 0.25


# Une partie sans vague ni quête, à la vague voulue, un coin ouvert depuis [param temps] s
# (aucun si [param temps] est négatif). [param situation] : celle de la quête de Luthien.
func _reglee(vague: int, temps: float, situation := "a_donner") -> void:
	_vagues.arreter()
	_dialogue.fermer()
	_epreuves.fermer()
	_joueur.assaut.nouvelle_partie()
	_joueur.assaut.prochaine = vague
	_joueur.recompenses_dues = 0
	_joueur.quetes.abandonner("quete_vagues")
	if situation == "a_rendre":  # déjà gagnée, sans lancer la vague
		_joueur.quetes._suivre("quete_vagues").commencer()
		_joueur.quetes.avancer("quete_vagues")
	_poser(LOIN)
	if temps >= 0.0:
		_epreuves.ouvrir(1)
		_joueur.assaut.epreuve["temps_s"] = temps
	_alertes.clear()
	await _secondes(0.2)


func _armes() -> int:
	var total := 0
	var sac: Dictionary = _joueur.inventaire.vers_dictionnaire()
	for cle: String in sac:
		if Catalogue.obtenir_objet(cle).get("emplacement", "") == "arme":
			total += int(sac[cle])
	return total


func _situation() -> String:
	return _joueur.quetes.situation("quete_vagues")


func _suivi() -> String:
	return " | ".join(current_scene.get_node("SuiviQuetes").panneau.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))


# Répond à la question ouverte : la bourse d'or.
func _prendre_l_or() -> void:
	_choix._ouvert_depuis = 10.0
	_choix.choisir(0)
	await process_frame
	await process_frame


# --- Les vérifications --------------------------------------------------------------

func _a_deux_minutes() -> void:
	print("\n-- Deux minutes après l'ouverture du coin --")
	_poser(LOIN)
	_joueur.quetes.accepter("quete_vagues")
	await _secondes(0.2)
	await _vider_la_vague()
	_verifier(_epreuves.ouverte() and _situation() == "a_rendre" and not _vagues.en_cours(), "vague 1 repoussée, coin ouvert, Luthien pas revue")
	_joueur.assaut.epreuve["temps_s"] = 118.0
	await _secondes(1.0)
	_verifier(not _vagues.en_cours() and _alertes.is_empty(), "à 119 s, rien")
	await _secondes(1.2)
	_verifier(_vagues.en_cours() and _vagues.numero == 2 and _alertes == [1], "à 120 s, la vague 2 part seule")
	_verifier(_vagues._titre.text == "VAGUE 2" and "Ils arrivent" in _vagues._sous_titre.text and _situation() == "en_cours", "annoncée comme les autres")
	_verifier(_joueur.assaut.cadeaux_dus == 1, "le cadeau de la vague 1 attend")
	_verifier(_epreuves.ouverte() and not "part dans" in _suivi(), "le coin reste ouvert, sans compte à rebours : %s" % _suivi())


func _deux_cadeaux() -> void:
	print("\n-- Deux cadeaux d'un coup --")
	await _vider_la_vague()
	_verifier(_joueur.assaut.prochaine == 3 and _situation() == "a_rendre" and _alertes == [1], "vague 2 repoussée, rien d'autre ne part seul")
	await _parler()
	_verifier("gardé tes cadeaux" in _dialogue.texte.text and _dialogue.bouton_rendre.visible, "« %s »" % _dialogue.texte.text)
	var armes := _armes()
	_experience = 0
	_dialogue.bouton_rendre.pressed.emit()
	await process_frame
	await process_frame
	_verifier(_joueur.assaut.cadeaux_dus == 0 and _armes() == armes + 2 and _joueur.recompenses_dues == 2, "deux cadeaux : deux armes, deux questions")
	_verifier(_experience == 2 * _joueur.personnage.experience_rapportee(50), "et l'expérience des deux (%d)" % _experience)
	var bourse: int = _joueur.inventaire.pieces
	await _prendre_l_or()
	_verifier(_choix.est_ouvert() and _joueur.recompenses_dues == 1, "la deuxième question suit la première")
	var une: int = _joueur.inventaire.pieces - bourse
	await _prendre_l_or()
	_verifier(une > 0 and _joueur.inventaire.pieces == bourse + 2 * une and _joueur.recompenses_dues == 0 and not _choix.est_ouvert() and not paused, "deux bourses, puis plus rien")
	_verifier(_dialogue.bouton_accepter.visible and not _vagues.en_cours(), "elle propose la vague 3 : « %s »" % _dialogue.texte.text)


func _pendant_un_dialogue() -> void:
	print("\n-- L'alerte pendant un dialogue --")
	for situation in ["a_donner", "a_rendre"]:
		await _reglee(3, 100.0, situation)
		await _parler()
		_joueur.assaut.epreuve["temps_s"] = 119.5
		var armes := _armes()
		await _secondes(1.0)
		_verifier(_vagues.en_cours() and _vagues.numero == 3 and not paused and not _dialogue.est_ouvert(), "quête « %s » : elle part, rien ne se bloque" % situation)
		_dialogue._sur_rendre()
		_dialogue._sur_accepter()
		await _secondes(0.2)
		_verifier(_armes() == armes and _vagues.numero == 3 and _joueur.assaut.cadeaux_dus == int(situation == "a_rendre"), "un bouton pressé trop tard ne donne rien, et ne relance rien")
		_dialogue.fermer()


func _pendant_une_carte() -> void:
	print("\n-- L'alerte pendant une carte de niveau --")
	await _reglee(3, 119.5)
	_joueur.ameliorations.offrir_choix()
	await process_frame
	await process_frame
	for i in 120:
		await process_frame
	_verifier(paused and _choix.est_ouvert() and not _vagues.en_cours(), "deux secondes devant la carte : le temps attend")
	_choix._ouvert_depuis = 10.0
	_choix.choisir(0)
	_choix.refermer()
	await _secondes(1.0)
	_verifier(_vagues.en_cours() and not paused, "la carte prise, elle part")


func _luthien_atteinte() -> void:
	print("\n-- Luthien atteinte --")
	await _reglee(3, 100.0, "a_rendre")
	_joueur.assaut.atteinte = true
	_joueur.assaut.cadeaux_dus = 1
	_joueur.quetes.change.emit()
	await _parler()
	var armes := _armes()
	_verifier(not "gardé tes cadeaux" in _dialogue.texte.text, "elle ne parle pas de cadeaux : « %s »" % _dialogue.texte.text)
	_dialogue.bouton_rendre.pressed.emit()
	await process_frame
	await process_frame
	_verifier(_armes() == armes and _joueur.recompenses_dues == 0 and _joueur.assaut.cadeaux_dus == 1 and not _joueur.assaut.atteinte, "pas de cadeau pour cette vague, l'ancien attend encore")
	await _reglee(3, 119.5, "a_rendre")
	_joueur.assaut.atteinte = true
	_joueur.assaut.cadeaux_dus = 1
	await _secondes(1.0)
	_verifier(_vagues.en_cours() and _joueur.assaut.cadeaux_dus == 1 and not _joueur.assaut.atteinte, "la vague part seule : rien pour l'autre vague non plus, et Luthien est de retour")


func _lancee_plus_tot() -> void:
	print("\n-- La vague lancée auprès de Luthien --")
	await _reglee(2, 50.0)
	_joueur.quetes.accepter("quete_vagues")
	await _secondes(0.2)
	_verifier(_vagues.en_cours() and _joueur.assaut.epreuve["temps_s"] >= 120.0 and _joueur.assaut.epreuve["temps_s"] < 121.0, "le temps du coin saute à deux minutes")
	await _vider_la_vague()
	await _secondes(3.0)
	_verifier(not _vagues.en_cours() and _alertes.is_empty() and _joueur.assaut.prochaine == 3, "vague repoussée : pas de deuxième départ")
	await _reglee(2, 50.0)
	_joueur.assaut.epreuve["etat"] = "vaincu"
	_joueur.quetes.accepter("quete_vagues")
	await _secondes(0.2)
	_verifier(not _epreuves.ouverte(), "gardien battu, puis vague lancée tôt : l'épreuve est finie")
	await _vider_la_vague()
	await _secondes(75.0)
	_verifier(not _vagues.en_cours() and _alertes.is_empty(), "et rien ne part à 120 s")
	await _reglee(3, 300.0)
	_joueur.quetes.accepter("quete_vagues")
	await _secondes(0.2)
	_verifier(_joueur.assaut.epreuve["temps_s"] >= 300.0 and _joueur.assaut.epreuve["temps_s"] < 301.0, "coin ouvert depuis 300 s : le temps ne recule pas")


func _sans_coin() -> void:
	print("\n-- Aucun coin ouvert --")
	await _reglee(6, -1.0, "a_rendre")
	await _secondes(125.0)
	_verifier(not _vagues.en_cours() and not _epreuves.ouverte() and _situation() == "a_rendre", "deux minutes passent : rien ne part seul")


func _la_commande() -> void:
	print("\n-- /epreuve depart --")
	_verifier("Aucun coin" in Commandes.executer("/epreuve depart") and not _vagues.en_cours(), "sans coin ouvert : rien")
	await _reglee(2, 10.0)
	var dit := Commandes.executer("/epreuve depart")
	await _secondes(0.2)
	_verifier(_vagues.en_cours() and _vagues.numero == 2 and _joueur.assaut.essai and _joueur.assaut.epreuve["temps_s"] >= 120.0, "la vague part tout de suite : %s" % dit)
	_verifier("déjà" in Commandes.executer("/epreuve depart"), "une seconde fois : %s" % Commandes.executer("/epreuve depart"))


func _dans_la_partie() -> void:
	print("\n-- Dans la partie écrite --")
	var assaut := Assaut.new()
	assaut.cadeaux_dus = 3
	var relu := Assaut.new()
	relu.charger_dictionnaire(JSON.parse_string(JSON.stringify(assaut.vers_dictionnaire())))
	_verifier(relu.cadeaux_dus == 3, "les cadeaux dus se gardent")
	relu.nouvelle_partie()
	_verifier(relu.cadeaux_dus == 0, "une partie neuve les oublie")
	var lus := [9, -2, "deux"].map(func(ecrit: Variant) -> int:
		relu.charger_dictionnaire({"cadeaux_dus": ecrit})
		return relu.cadeaux_dus)
	_verifier(lus == [4, 0, 0], "abîmée : jamais plus de 4 %s" % [lus])


func _heros_tombe() -> void:
	print("\n-- Le héros tombe juste avant l'alerte --")
	await _reglee(2, 119.5)
	_increvable = false
	_joueur.personnage.definir_pv(0)
	await _secondes(0.8)
	_verifier(not _vagues.en_cours() and _vagues.numero == 0, "aucune vague ne part pendant sa mort")
