extends SceneTree
## =============================================================================
## test_enchanteresse.gd — Mélusine : enchanter une pièce, payer, et ce que ça fait
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_enchanteresse.gd
## Système « enchantements », carte d'essai ; « caracteristiques », que le test allume.

const Butin := preload("res://scripts/butin.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Enchantements := preload("res://scripts/enchantements.gd")
const Fournisseur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")
const JoueurNeuf := preload("res://scripts/joueur.gd")
const MELUSINE := "pnj_enchanteresse"
const EPEE := "epee:rare:25"
const CASQUE := "casque:rare:25"
const OFFRANDE := "epee:commun:3"
const PV := 10000000
## Un combat de boss ne doit presque pas raccourcir : 4 % de deux minutes font 5 secondes.
const GAIN_MAX := 0.04
const COMBAT_S := 60

var _nb := 0
var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D
var _combat: Node
var _pouvoirs: Node
var _fenetre: CanvasLayer
var _melusine: Node3D
var _agis: Array = []   # [pouvoir, cible, valeur]
var _lignes: Array = [] # celles du journal


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	seed(7)
	root.size = Vector2i(1280, 720)
	_joueur = root.get_node("Joueur")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("caracteristiques", true)
	_tester_les_cles()
	_tester_les_choix()
	await _ouvrir(Cartes.CARTES["jeu"]["scene"])
	_verifier(_personnage(MELUSINE) == null and not Enchantements.actif(), "carte de jeu : ni Mélusine, ni système")
	await _ouvrir(Cartes.CARTES["essai"]["scene"])
	Catalogue.forcer_systeme("caracteristiques", true)  # changer de carte l'a éteint
	_tester_sa_place()
	_tester_les_refus()
	_tester_le_paiement()
	_tester_changer_de_piece()
	await _tester_la_fenetre()
	_tester_sans_les_caracteristiques()
	await _tester_les_pouvoirs()
	await _mesurer_sur_un_boss()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- Outils -------------------------------------------------------------------

func _ouvrir(scene: String) -> void:
	var avant := current_scene
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_corps = get_first_node_in_group("joueur")
	_combat = _corps.get_node("CombatJoueur")
	_melusine = _personnage(MELUSINE)
	var lieu := current_scene.get_node_or_null("Essais/Enchanteresse")
	if lieu != null and lieu.has_node("Fenetre"):
		_fenetre = lieu.get_node("Fenetre")
		_pouvoirs = lieu.get_node("Pouvoirs")
		_pouvoirs.agi.connect(func(p: String, c: Node3D, v: float) -> void: _agis.append([p, c, v]))
	await _images(5)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
	await process_frame


func _personnage(id: String) -> Node3D:
	var trouves := get_nodes_in_group("pnj_amicaux").filter(func(p: Node) -> bool: return p.id_pnj == id)
	return null if trouves.is_empty() else trouves[0]


# Un héros de niveau 25, qui porte l'épée et le casque, une épée ordinaire au sac.
func _preparer(argent := 1000000) -> void:
	_joueur.reinitialiser()
	_joueur.personnage.definir_niveau(25)
	_joueur.personnage.equipement.equiper_objet("arme", EPEE)
	_joueur.personnage.equipement.equiper_objet("casque", CASQUE)
	_joueur.inventaire.ajouter(OFFRANDE)
	_joueur.inventaire.gagner_pieces(argent)
	_lignes.clear()


func _porte(emplacement: String) -> String:
	return _joueur.personnage.equipement.obtenir(emplacement)


# Tout ce qu'un enchantement refusé ne doit pas changer.
func _etat() -> Array:
	return [_joueur.inventaire.vers_dictionnaire(), _joueur.inventaire.pieces, _joueur.personnage.equipement.vers_dictionnaire()]


# --- Sans la carte ------------------------------------------------------------

func _tester_les_cles() -> void:
	print("-- La clé d'un objet enchanté --")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	var cle := Enchantements.cle_enchantee(EPEE, "brulure")
	_verifier(cle == EPEE + "::brulure" and Enchantements.nom_sur(cle) == "Braise", "épée : %s, %s" % [cle, Enchantements.nom_sur(cle)])
	_verifier(Enchantements.cle_enchantee(cle, "givre") == EPEE + "::givre", "un autre pouvoir remplace le premier")
	_verifier(Catalogue.obtenir_objet(cle)["degats"] == Catalogue.obtenir_objet(EPEE)["degats"]
		and Butin.nom(cle) == Butin.nom(EPEE), "ses dégâts et son nom ne changent pas")
	var fausses := [EPEE + "::force", CASQUE + "::brulure", EPEE + "::invente", "potion_vie:rare:2::force"]
	_verifier(Butin.cle_permise(cle) == cle and fausses.all(func(f: String) -> bool: return Catalogue.obtenir_objet(f).is_empty()), "un pouvoir sur une arme, une caractéristique ailleurs, rien d'inventé")
	var avant: Dictionary = Catalogue.obtenir_objet(CASQUE).get("caracteristiques", {})
	var apres: Dictionary = Catalogue.obtenir_objet(CASQUE + "::critique")["caracteristiques"]
	var ecart := float(apres.get("critique", 0)) - float(avant.get("critique", 0))
	_verifier(ecart > 0.0 and ecart == Catalogue.points_d_enchantement(Catalogue.obtenir_objet(CASQUE)),
		"casque : +%d points de critique" % ecart)


func _tester_les_choix() -> void:
	print("-- Ce qu'elle propose --")
	var pouvoirs := Enchantements.choix(EPEE, 25)
	_verifier(pouvoirs.map(func(c: Dictionary) -> String: return c["id"]) == ["brulure", "givre", "soif", "eclair"], "arme : quatre pouvoirs")
	_verifier(pouvoirs.all(func(c: Dictionary) -> bool: return not "%s" in c["effet"] and ResourceLoader.exists(c["icone"])), "chacun a son texte et son icône")
	for un: Dictionary in pouvoirs:
		print("        %s : %s" % [un["nom"], un["effet"]])
	var six := Enchantements.choix(CASQUE, 25)
	_verifier(six.size() == 6, "casque : les six caractéristiques")
	for un: Dictionary in six:
		print("        %s : %s" % [un["nom"], un["effet"]])
	_verifier(Enchantements.choix("potion_vie", 25).is_empty(), "une potion ne s'enchante pas")


# --- Sur la carte ----------------------------------------------------------------

func _tester_sa_place() -> void:
	print("-- Sa place --")
	_verifier(_melusine != null and _fenetre != null, "Mélusine est dans la cour")
	var proches := get_nodes_in_group("pnj_amicaux").filter(func(p: Node3D) -> bool:
		return p != _melusine and p.global_position.distance_to(_melusine.global_position) < 4.0)
	_verifier(proches.is_empty(), "personne à moins de 4 m d'elle")
	# Le bas des pages est vers le -z du lutrin (outils/objets/meubles.py) : là se tient celle qui lit.
	var pupitre: Node3D = _melusine.get_parent().get_node("Pupitre")
	var vers_elle := (_melusine.global_position - pupitre.global_position) * Vector3(1, 0, 1)
	_verifier(vers_elle.length() < 1.3 and (-pupitre.global_basis.z).dot(vers_elle.normalized()) > 0.95,
		"son livre est ouvert devant elle, tourné vers elle")
	_verifier(_melusine.global_basis.z.dot(-vers_elle.normalized()) > 0.95, "elle regarde son livre")
	var client := pupitre.global_position - vers_elle.normalized() * 1.2
	_verifier(client.distance_to(_melusine.global_position) < current_scene.get_node("Dialogue").PORTEE,
		"de l'autre côté du livre, elle est à portée de voix")


func _tester_les_refus() -> void:
	print("-- Ce qu'elle refuse --")
	_preparer(0)
	var avant := _etat()
	for essai: Array in [["bague", "force", OFFRANDE], ["arme", "force", OFFRANDE], ["arme", "brulure", ""],
			["arme", "brulure", "epee:legendaire:60"], ["arme", "brulure", OFFRANDE]]:
		var raison: String = Enchantements.enchanter(_joueur, essai[0], essai[1], essai[2])
		_verifier(raison != "" and _etat() == avant, "%s : « %s »" % [essai, raison])
	_joueur.inventaire.gagner_pieces(1000000)
	_joueur.inventaire.proteger(OFFRANDE)
	avant = _etat()
	_verifier(OFFRANDE not in Enchantements.a_sacrifier(_joueur)
		and Enchantements.enchanter(_joueur, "arme", "brulure", OFFRANDE) != "" and _etat() == avant, "un objet protégé n'est jamais sacrifié")
	_joueur.inventaire.proteger(OFFRANDE, false)
	_verifier(Enchantements.a_sacrifier(_joueur) == [OFFRANDE], "sans protection, il est proposé, et lui seul : %s" % [Enchantements.a_sacrifier(_joueur)])


func _tester_le_paiement() -> void:
	print("-- Payer --")
	_preparer()
	var exemplaires := root.get_node("Exemplaires")
	exemplaires.noter("équipé", EPEE)
	var numero: int = exemplaires.numero_porte("arme")
	var bourse: int = _joueur.inventaire.pieces
	var prix := Enchantements.prix(EPEE)
	var raison: String = Enchantements.enchanter(_joueur, "arme", "brulure", OFFRANDE)
	_verifier(raison == "" and _porte("arme") == EPEE + "::brulure", "épée : Braise (%s)" % raison)
	_verifier(_joueur.inventaire.pieces == bourse - prix and prix > 0, "payé %s" % Butin.texte_monnaie(prix))
	_verifier(not _joueur.inventaire.possede(OFFRANDE, 1), "l'objet sacrifié n'est plus au sac")
	_verifier(numero > 0 and exemplaires.numero_porte("arme") == numero, "c'est toujours l'objet n° %d" % numero)
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[enchantement] Braise sur ")), "noté au journal")
	var lus: Array = Fournisseur.new(_joueur).effets_de(_porte("arme"))
	_verifier("Enchantement : Braise" in lus, "écrit sur l'objet : %s" % [lus])
	_joueur.inventaire.ajouter(OFFRANDE)
	var force: float = _joueur.personnage.caracteristique("force")
	raison = Enchantements.enchanter(_joueur, "casque", "force", OFFRANDE)
	_verifier(raison == "" and _joueur.personnage.caracteristique("force") > force,
		"casque : la force passe de %.0f à %.0f %s" % [force, _joueur.personnage.caracteristique("force"), raison])
	# La partie écrite puis relue.
	var ecrit: Dictionary = JSON.parse_string(JSON.stringify(_joueur.vers_dictionnaire()))
	var relu := JoueurNeuf.new()
	relu.charger_dictionnaire(ecrit)
	_verifier(relu.personnage.equipement.obtenir("arme") == EPEE + "::brulure"
		and relu.personnage.equipement.obtenir("casque") == CASQUE + "::force", "les deux enchantements survivent à la sauvegarde")
	relu.free()


func _tester_changer_de_piece() -> void:
	print("-- Changer de casque --")
	_joueur.inventaire.ajouter("casque:commun:25")
	var force: float = _joueur.personnage.caracteristique("force")
	_joueur.equiper("casque", "casque:commun:25")
	_verifier(Enchantements.nom_sur(_porte("casque")) == "" and _joueur.personnage.caracteristique("force") < force
		and _joueur.inventaire.possede(CASQUE + "::force", 1), "le nouveau n'a rien, l'ancien garde le sien au sac")


func _tester_la_fenetre() -> void:
	print("-- Sa fenêtre --")
	_preparer()
	_corps.set_physics_process(false)
	_corps.global_position = _melusine.global_position + Vector3(0.0, 0.0, 2.5)
	await _images(3)
	var dialogue: Node = current_scene.get_node("Dialogue")
	current_scene.get_node("Hud")._basculer_panneau(current_scene.get_node("Hud").panneau_profil)
	dialogue._ouvrir(_melusine)
	await _images(2)
	_verifier(_fenetre.est_ouverte() and not dialogue.panneau.visible and current_scene.get_node("Hud").panneau_ouvert == null,
		"clic droit : sa fenêtre s'ouvre, seule")
	_verifier(_melusine.lecteur.current_animation == "pnj/Saluer", "elle salue (%s)" % _melusine.lecteur.current_animation)
	_verifier(_fenetre.titre.text.begins_with("Mélusine") and _fenetre.bouton_enchanter.disabled, "rien n'est choisi : le bouton est éteint")
	_fenetre.choisir_piece("arme")
	_fenetre.choisir_enchantement("soif")
	_fenetre.choisir_sacrifice(OFFRANDE)
	_verifier(not _fenetre.bouton_enchanter.disabled and _fenetre.prix.visible, "tout est choisi : %s" % _fenetre.bilan.text)
	var avant := _etat()
	_fenetre.confirmer()
	_verifier(_etat() == avant, "sans la question, « Oui » ne fait rien")
	_fenetre.bouton_enchanter.pressed.emit()
	_verifier(_etat() == avant and _fenetre.bouton_oui.visible and "détruit" in _fenetre.bilan.text, "elle demande : « %s »" % _fenetre.bilan.text)
	_fenetre.bouton_non.pressed.emit()
	_verifier(_etat() == avant and not _fenetre.bouton_oui.visible, "« Non » : rien n'est payé ni détruit")
	_fenetre.bouton_enchanter.pressed.emit()
	_fenetre.bouton_oui.pressed.emit()
	await _images(2)
	_verifier(_porte("arme") == EPEE + "::soif" and not _joueur.inventaire.possede(OFFRANDE, 1), "« Oui » : « %s »" % _fenetre.bilan.text)
	_verifier(_melusine.lecteur.current_animation == "pnj/Enchanter", "elle enchante (%s)" % _melusine.lecteur.current_animation)
	var panneau: Rect2 = _fenetre.panneau.get_global_rect()
	_verifier(Rect2(Vector2.ZERO, Vector2(1280.0, 720.0)).encloses(panneau), "elle tient à l'écran : %s" % panneau)
	_corps.global_position += Vector3(0.0, 0.0, 8.0)
	await _images(3)
	_verifier(not _fenetre.est_ouverte() and not _fenetre.is_in_group("fenetres_ouvertes"), "en s'éloignant, elle se ferme")
	_corps.global_position -= Vector3(0.0, 0.0, 8.0)
	dialogue._ouvrir(_melusine)
	current_scene.get_node("Carte").basculer()
	await _images(2)
	_verifier(not _fenetre.est_ouverte(), "ouvrir la carte la ferme")
	current_scene.get_node("Carte").basculer()
	_corps.set_physics_process(true)


func _tester_sans_les_caracteristiques() -> void:
	print("-- Tant que les caractéristiques sont éteintes --")
	Catalogue.forcer_systeme("caracteristiques", false)
	_preparer()
	var avant := _etat()
	_verifier(Enchantements.choix(CASQUE, 25).is_empty() and Enchantements.choix(EPEE, 25).size() == 4
		and Enchantements.enchanter(_joueur, "casque", "force", OFFRANDE) != "" and _etat() == avant,
		"seules les armes s'enchantent")
	_verifier(not Catalogue.obtenir_objet(CASQUE + "::force").is_empty(), "un casque déjà enchanté n'est pas perdu")
	Catalogue.forcer_systeme("caracteristiques", true)


# --- Les pouvoirs ---------------------------------------------------------------------

# La carte n'en a pas toujours assez de vivants : les autres sont ajoutés, figés comme eux.
# Sans les archers juchés sur l'éléphant : rien ne les repousse ni ne les ralentit là-haut.
func _squelettes(nombre: int) -> Array:
	var trouves := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.est_vivant() and str(e.get("id_pnj")).begins_with("squelette_") and e.repoussable()).slice(0, nombre)
	for pris: Node in trouves:  # figés : un squelette éveillé esquive ou pare de temps en temps
		pris.process_mode = Node.PROCESS_MODE_DISABLED
	while trouves.size() < nombre:
		var neuf: Node3D = load("res://scenes/ennemi.tscn").instantiate()
		neuf.id_pnj = "squelette_guerrier"
		neuf.set_meta("poste_bulle", true)
		current_scene.add_child(neuf)
		neuf.process_mode = Node.PROCESS_MODE_DISABLED
		trouves.append(neuf)
	return trouves


# L'arme porte ce pouvoir ; repos et brûlures à zéro.
func _armer(id: String) -> void:
	_joueur.personnage.equipement.equiper_objet("arme", Enchantements.cle_enchantee(EPEE, id) if id != "" else EPEE)
	for numero: int in _pouvoirs._brulures.keys():
		_pouvoirs._eteindre(numero)
	_pouvoirs._repos.clear()
	_agis.clear()


func _tester_les_pouvoirs() -> void:
	print("-- Les quatre pouvoirs --")
	_preparer()
	_corps.set_physics_process(false)
	_corps.global_position = Vector3(-60.0, 1.0, 40.0)
	var trois := _squelettes(4)
	for i in 4:
		trois[i].global_position = _corps.global_position + Vector3(i * 3.0, 0.0, 2.0)
		trois[i].personnage.definir_pv_max(PV)
		trois[i].personnage.definir_pv(PV)
	await _images(2)
	_armer("")
	_combat.coup_porte.emit(trois[0], 1000)
	await _images(60)
	_verifier(_agis.is_empty() and trois[0].personnage.obtenir_pv() == PV, "arme sans enchantement : rien")
	_armer("brulure")
	_combat.coup_porte.emit(trois[0], 10000)
	await _images(10)
	_verifier(trois[0].find_children("*", "CPUParticles3D", true, false).size() > 0, "Braise : on voit des flammes")
	_combat.coup_porte.emit(trois[0], 10000)
	await _images(300)
	var brule: int = PV - trois[0].personnage.obtenir_pv()
	_verifier(absi(brule - 600) <= 1 and _pouvoirs._brulures.is_empty(), "  deux coups de 10 000 : %d de brûlure, puis elle s'éteint" % brule)
	_armer("givre")
	_combat.coup_porte.emit(trois[1], 100)
	_combat.coup_porte.emit(trois[1], 100)
	_verifier(_agis.size() == 1 and _agis[0][0] == "givre", "Givre : ralenti une fois, puis repos : %s" % [_agis.map(func(a: Array) -> String: return a[0])])
	_armer("soif")
	var heros: Personnage = _joueur.personnage
	heros.definir_pv(roundi(heros.obtenir_pv_max() * 0.5))
	var vie := heros.obtenir_pv()
	_combat.coup_porte.emit(trois[1], 100)
	_combat.coup_porte.emit(trois[1], 100)
	_verifier(heros.obtenir_pv() - vie == maxi(roundi(heros.obtenir_pv_max() * 0.005), 1), "Soif : %d de vie rendue, une seule fois" % (heros.obtenir_pv() - vie))
	_armer("eclair")
	for un: Node3D in trois:
		un.personnage.definir_pv(PV)
	_combat.coup_porte.emit(trois[0], 1000)
	var pris := trois.map(func(e: Node3D) -> int: return PV - e.personnage.obtenir_pv())
	_verifier(pris == [0, 250, 250, 0], "Éclair : les deux plus proches, ni la cible ni le quatrième : %s" % [pris])
	await _images(60)


## Aucun pouvoir ne doit raccourcir un combat de boss : une minute de coups d'épée et
## de sorts sur un boss, avec et sans, mêmes tirages.
func _mesurer_sur_un_boss() -> void:
	print("-- Mesure : une minute contre un boss --")
	var boss: Node3D = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.has_method("repoussable") and not e.repoussable() and e.get("personnage") != null and e.est_vivant() \
			and not str(e.get("id_pnj")).begins_with("squelette_"))[0]
	var voisins := _squelettes(2)
	for un: Node3D in _squelettes(9):
		un.global_position = Vector3(-200.0, 0.0, 200.0)
	print("        boss : %s" % boss.name)
	var lieu := boss.global_position
	_corps.global_position = lieu + Vector3(0.0, 0.5, 2.0 + (float(boss.get("rayon_corps")) if boss.get("rayon_corps") != null else 0.0))
	await _images(3)
	var temoin := 0
	for id: String in ["", "brulure", "givre", "soif", "eclair"]:
		_armer(id)
		seed(11)
		boss.personnage.definir_pv_max(PV * 10)
		boss.personnage.definir_pv(PV * 10)
		_joueur.personnage.restaurer_tout()
		for i in COMBAT_S * 2:
			_combat.coup_porte.emit(boss, 500)
			boss.personnage.definir_pv(boss.personnage.obtenir_pv() - 500)
			await _images(29)
		var pris: int = PV * 10 - boss.personnage.obtenir_pv()
		if id == "":
			temoin = pris
			continue
		var gain := float(pris) / temoin - 1.0
		_verifier(gain <= GAIN_MAX, "%s : %+.1f %% de dégâts, soit %.1f s de moins sur deux minutes" % [id, gain * 100.0, 120.0 - 120.0 / (1.0 + gain)])
		if id == "brulure":
			_verifier(gain > 0.02, "  et il brûle bien : la mesure voit ses dégâts")
		if id == "givre":
			_verifier(_agis.is_empty(), "  un boss ne ralentit pas, et rien ne s'affiche")
	_verifier(voisins.size() == 2, "mesure faite sans voisin")
