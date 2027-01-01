extends SceneTree
## =============================================================================
## test_epreuves.gd — Les quatre coins de Jeanzantest, un gardien dans chacun
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_epreuves.gd

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const Epreuves := preload("res://scripts/epreuves.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Aide := preload("res://scripts/aide_commandes.gd")
const Liste := preload("res://scripts/liste_a_tester.gd")
const LARGES := ["gardien_yeti", "gardien_elementaire"]  # un bond, des boules : pas dans une clairière étroite

const SAUF := "(sauf les gardiens des quatre coins)"
const DE_COTE_M := 45.0  # du centre du coin : assez près pour que ses squelettes existent

var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D
var _vagues: Node
var _epreuves: Node
var _choix: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	_les_interrupteurs()
	_les_reglages()
	_la_cuirasse()
	await _ouvrir_la_carte()
	await _les_chemins()
	await _avant_la_vague_1()
	await _le_coin_s_ouvre()
	await _ce_qu_on_voit()
	await _le_temps_passe()
	await _gardien_battu()
	_dans_la_partie()
	await _la_commande()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _ouvrir_la_carte() -> void:
	change_scene_to_file(Cartes.CARTES["jeanzantest"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.has_node("Vagues"):
			break
	_joueur = root.get_node("Joueur")
	_corps = current_scene.get_node("Player")
	_vagues = current_scene.get_node("Vagues")
	_epreuves = _vagues.get_node_or_null("Epreuves")
	_choix = current_scene.get_node("EcranChoix")


func _les_interrupteurs() -> void:
	print("\n-- Allumé sur Jeanzantest, éteint partout ailleurs --")
	for carte in ["jeu", "essai"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier(not Epreuves.actif() and not Catalogue.systeme_actif("reveil_blanc") and not Aide.marche_ici("epreuve"),
			"%s : ni coin, ni réveil, ni /epreuve" % Cartes.CARTES[carte]["nom"])
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	_verifier(Epreuves.actif() and Catalogue.systeme_actif("reveil_blanc"), "Jeanzantest : allumés")
	_verifier(Liste.commande_connue("/epreuve 1"), "la liste F2 connaît /epreuve avant que la carte soit ouverte")


func _les_reglages() -> void:
	print("\n-- Les réglages --")
	var fiche: Dictionary = Epreuves.reglages()
	var couleurs: Dictionary = fiche["couleurs"]
	var total: float = couleurs.values().reduce(func(somme: float, part: float) -> float: return somme + part, 0.0)
	_verifier(is_equal_approx(total, 100.0) and not couleurs.has("commun"), "couleurs : 100 en tout, jamais blanc")
	_verifier(couleurs.keys().all(func(nom: String) -> bool: return not Catalogue.obtenir_rarete(nom).is_empty()), "et toutes connues du jeu")
	_verifier(couleurs["epique"] == 60.0 and couleurs["peu_commun"] + couleurs["rare"] == 35.0 and couleurs["legendaire"] == 5.0,
		"60 % violet, 35 % vert ou bleu, 5 % orange")
	_verifier(fiche["coins"].size() == 4 and Epreuves.coin(0).is_empty() and Epreuves.coin(5).is_empty(), "quatre coins, de 1 à 4")
	_verifier(int(fiche["coins_ouverts"]) in range(1, 5), "%d ouvert(s) pour l'instant" % fiche["coins_ouverts"])
	_verifier(Epreuves.coin(1)["gardien"] not in LARGES, "clairière étroite du nord-est (22 m) : ni bond ni boules")
	var gardiens := {}
	for rang in range(1, 5):
		var coin: Dictionary = Epreuves.coin(rang)
		gardiens[coin["gardien"]] = true
		_verifier(coin["gardien"] in Assaut.reglages()["gardiens"]["sortes"] and Assaut.reglages()["routes"].has(coin["route"])
			and Styles.reglages()[coin["objets"]].size() == 3, "%s : gardien, route et trois objets connus" % coin["nom"])
	_verifier(gardiens.size() == 4, "quatre gardiens différents")


# L'info-bulle du sac et celle de Gaspard disent ce que « sans_contre » fait vraiment.
func _la_cuirasse() -> void:
	print("\n-- Ce que la cuirasse annonce --")
	var cuirasse := Catalogue.obtenir_objet("cuirasse")
	var dite := Styles.precision(cuirasse)
	_verifier("+50 % de dégâts contre les dragons et les gardiens" in dite and SAUF in dite, "pas de bonus dans les coins, et elle le dit : %s" % dite)
	_verifier(not "{" in dite and not SAUF in Styles.precision(Catalogue.obtenir_objet("cape_elfe")), "la cape n'a rien à préciser")
	Catalogue.forcer_systeme(Epreuves.SYSTEME, false)
	dite = Styles.precision(cuirasse)
	_verifier("les gardiens, avec toute arme\nAvec épée" in dite and not "coins" in dite, "sans les coins, la phrase d'avant : %s" % dite)
	Catalogue.forcer_systeme(Epreuves.SYSTEME, true)


# Sur la vraie carte : le gardien d'un coin peut marcher jusqu'à la porte.
func _les_chemins() -> void:
	print("\n-- Chaque coin est relié à la porte --")
	var navigation: Node = Navigation.pour(current_scene)
	for i in 1200:
		await physics_frame
		if navigation.est_prete():
			break
		OS.delay_msec(10)  # calculée en tâche de fond, en temps réel
	var milieu: Array = Assaut.reglages()["porte"][1]
	var porte := Vector3(milieu[0], 0.0, milieu[1])
	for rang in range(1, 5):
		var coin: Dictionary = Epreuves.coin(rang)
		var place := Vector3(coin["x"], 0.0, coin["z"])
		var chemin: PackedVector3Array = navigation.chemin(place, porte)
		var relie := not chemin.is_empty() and Bulle.distance_a_plat(chemin[0], place) < 3.0 and Bulle.distance_a_plat(chemin[-1], porte) < 3.0
		_verifier(relie, "%s (%d, %d) : %d m de marche jusqu'à la porte" % [coin["nom"], place.x, place.z, _longueur(chemin)])


func _longueur(chemin: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, chemin.size()):
		total += chemin[i - 1].distance_to(chemin[i])
	return total


# --- Un coin ouvert, sur la vraie carte -------------------------------------------------

func _secondes(s: float) -> void:
	for i in ceili(s * 60.0):
		if _joueur.personnage.est_vivant():
			_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
		await physics_frame


func _centre(rang: int) -> Vector3:
	return Vector3(Epreuves.coin(rang)["x"], 0.0, Epreuves.coin(rang)["z"])


# Sur le chemin du château, à [param metres] du centre du coin.
func _se_poser(rang: int, metres: float) -> void:
	var porte: Array = Assaut.reglages()["porte"][0]
	var chemin: PackedVector3Array = Navigation.pour(current_scene).chemin(_centre(rang), Vector3(porte[0], 0.0, porte[1]))
	var reste := metres
	for i in range(1, chemin.size()):
		var pas := chemin[i - 1].distance_to(chemin[i])
		if reste <= pas:
			_corps.global_position = chemin[i - 1].move_toward(chemin[i], reste) + Vector3.UP * 0.3
			break
		reste -= pas
	_corps.velocity = Vector3.ZERO
	_corps.reset_physics_interpolation()


func _vider_la_vague(limite := 90.0) -> void:
	var secondes := 0.0
	while _vagues.en_cours() and secondes < limite:
		for ennemi in _vagues.ennemis_vivants():
			ennemi.coup_subi = Callable()
			ennemi.subir_degats(ennemi.personnage.obtenir_pv())
		await _secondes(0.25)
		secondes += 0.25


# Ceux qui vivent là d'habitude, pas ceux des vagues.
func _squelettes_de_la_carte_a(metres: float) -> int:
	return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.get("marche") == null and "id_pnj" in e and e.est_vivant() \
			and Bulle.distance_a_plat(e.global_position, _centre(1)) < metres).size()


func _suivi() -> String:
	return " | ".join(current_scene.get_node("SuiviQuetes").panneau.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))


func _balises() -> Array:
	return get_nodes_in_group("epreuves_ouvertes").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())


func _sur_la_minimap() -> Array:
	return current_scene.get_node("Minimap/ZoneMinimap/Cadre/Bord/Vue").reperes().filter(func(r: Dictionary) -> bool: return r["genre"] == "epreuve")


func _avant_la_vague_1() -> void:
	print("\n-- Avant la vague 1 --")
	_verifier(_epreuves != null and not _epreuves.ouverte() and _joueur.assaut.epreuve.is_empty() and _epreuves.vivants() == 0, "aucun coin ouvert")
	_verifier(_balises().is_empty() and _sur_la_minimap().is_empty() and _epreuves.suivis().is_empty(), "et rien à voir")
	_se_poser(1, DE_COTE_M)
	await _secondes(4.0)
	_verifier(_squelettes_de_la_carte_a(35.0) > 0, "%d squelettes de la carte vivent à la Rivière" % _squelettes_de_la_carte_a(35.0))


func _le_coin_s_ouvre() -> void:
	print("\n-- La vague 1 repoussée --")
	_vagues.commande(PackedStringArray(["1"]))
	await _secondes(4.0)
	_verifier(not _epreuves.ouverte(), "pendant la vague : toujours rien")
	await _vider_la_vague()
	_verifier(_epreuves.ouverte() and _joueur.assaut.epreuve["rang"] == 1 and _joueur.assaut.epreuve["etat"] == "au_coin", "la Rivière s'ouvre")
	_verifier(absf(_epreuves.temps_restant() - 120.0) < 0.5, "la vague 2 partira dans %.1f s" % _epreuves.temps_restant())
	var secondes := 0.0
	while _squelettes_de_la_carte_a(35.0) > 0 and secondes < 20.0:
		await _secondes(0.5)
		secondes += 0.5
	_verifier(_squelettes_de_la_carte_a(35.0) == 0, "ceux du coin sont partis en %.1f s" % secondes)


func _ce_qu_on_voit() -> void:
	print("\n-- Où aller --")
	_verifier("La Rivière, au nord-est : l'Ogre des cimes" in _suivi() and "La vague 2 part dans 1 min" in _suivi(), "le suivi dit où aller, et le temps : %s" % _suivi())
	_verifier("Va voir Luthien" in _suivi(), "sans cacher Luthien")
	_verifier("Choisis ton équipement" in _suivi(), "ni l'équipement du réveil, pas encore choisi : %s" % _suivi())
	_verifier(_balises().size() == 1 and Bulle.distance_a_plat(_balises()[0].global_position, _centre(1)) < 1.0, "une colonne de lumière, au centre du coin")
	_verifier(_sur_la_minimap().size() == 1, "un repère sur la minimap")
	var fleche: CanvasLayer = _epreuves.get_node("FlechesDesDerniers")
	await _secondes(0.1)
	_verifier(fleche.reperes().size() == 1 and absi(fleche.reperes()[0]["metres"] - roundi(DE_COTE_M)) <= 4, "une flèche dorée vers lui")
	_se_poser(1, 8.0)
	await _secondes(0.3)
	_verifier(fleche.reperes().is_empty(), "plus de flèche une fois dans le coin")
	_se_poser(1, DE_COTE_M)
	await _secondes(0.3)


func _le_temps_passe() -> void:
	print("\n-- Le temps --")
	var avant: float = _epreuves.temps_restant()
	await _secondes(10.0)
	_verifier(absf(avant - _epreuves.temps_restant() - 10.0) < 0.1, "10 s plus tard : %.1f s de moins" % (avant - _epreuves.temps_restant()))
	var dit := RegEx.create_from_string("part dans (?:(\\d+) min )?(\\d+)").search(_suivi())
	_verifier(dit != null and absf(int(dit.get_string(1)) * 60 + int(dit.get_string(2)) - _epreuves.temps_restant()) <= 1.1, "le suivi le dit à la seconde près")
	_joueur.ameliorations.offrir_choix()
	await process_frame
	await process_frame
	avant = _epreuves.temps_restant()
	for i in 90:
		await process_frame
	_verifier(paused and _epreuves.temps_restant() == avant, "une carte à choisir : le temps s'arrête")
	_choix._ouvert_depuis = 10.0
	_choix.choisir(0)
	_choix.refermer()  # « Encore 2 cartes » : celles des niveaux gagnés attendront
	await _secondes(1.0)
	_verifier(not paused and _epreuves.temps_restant() < avant, "puis il repart")


func _gardien_battu() -> void:
	print("\n-- Le gardien battu --")
	_joueur.assaut.epreuve["etat"] = "vaincu"
	var avant: float = _epreuves.temps_restant()
	await _secondes(0.5)
	_verifier(_balises().is_empty() and _sur_la_minimap().is_empty(), "plus de colonne ni de repère")
	_verifier(_epreuves.ouverte() and _epreuves.temps_restant() < avant and "vaincu" in _suivi() and "La vague 2 part dans" in _suivi(), "mais le temps continue : %s" % _suivi())
	_vagues.commande(PackedStringArray(["2"]))
	await _secondes(0.5)
	_verifier(_vagues.en_cours() and not _epreuves.ouverte() and _epreuves.suivis().is_empty(), "la vague 2 est partie : l'épreuve est finie")
	await _secondes(6.0)
	_verifier(_squelettes_de_la_carte_a(35.0) > 0, "les squelettes de la carte reviennent (%d)" % _squelettes_de_la_carte_a(35.0))
	await _vider_la_vague()
	_verifier(_joueur.assaut.prochaine == 3 and not _epreuves.ouverte() and _balises().is_empty(), "vague 2 finie : un seul coin pour l'instant")


func _dans_la_partie() -> void:
	print("\n-- Dans la partie écrite --")
	var bonne := {"rang": 1, "temps_s": 42.5, "etat": "au_coin", "x": 170.0, "z": -160.0, "vie": 0.4}
	var assaut := Assaut.new()
	assaut.epreuve = bonne.duplicate()
	var relu := Assaut.new()
	relu.charger_dictionnaire(JSON.parse_string(JSON.stringify(assaut.vers_dictionnaire())))
	_verifier(relu.epreuve == bonne and relu.epreuve["rang"] is int, "relue : la même")
	relu.nouvelle_partie()
	_verifier(relu.epreuve.is_empty(), "une partie neuve l'oublie")
	var abimees: Array = [null, "rien", [], {}, {"rang": 9}]
	for faute: Dictionary in [{"rang": 9}, {"rang": 0}, {"rang": "un"}, {"temps_s": -3.0}, {"temps_s": INF}, {"etat": "parti"}, {"etat": 3}, {"x": null}, {"z": "ici"}, {"vie": 1.5}, {"vie": -0.1}]:
		abimees.append(bonne.merged(faute, true))
	_verifier(abimees.all(func(lue: Variant) -> bool: return Assaut._epreuve_lisible(lue).is_empty()), "un fichier abîmé ne casse rien (%d cas)" % abimees.size())


func _la_commande() -> void:
	print("\n-- /epreuve --")
	_verifier("Aucun coin" in Commandes.executer("/epreuve alerte"), "/epreuve alerte sans coin ouvert : %s" % Commandes.executer("/epreuve alerte"))
	_joueur.assaut.essai = false
	for mauvaise in ["/epreuve", "/epreuve 5", "/epreuve 0", "/epreuve ogre"]:
		_verifier(Commandes.executer(mauvaise).begins_with("Usage") and not _epreuves.ouverte(), "%s : dit comment faire" % mauvaise)
	_verifier(not _joueur.assaut.essai, "rien ne s'est passé : la partie compte encore")
	_verifier(not _epreuves.ouvrir(4) and not _epreuves.ouverte(), "le coin 4 n'existe pas encore pour le jeu")
	var dit := Commandes.executer("/epreuve 4")
	await _secondes(0.2)
	_verifier(_joueur.assaut.epreuve.get("rang") == 4 and _balises().size() == 1 and Bulle.distance_a_plat(_balises()[0].global_position, _centre(4)) < 1.0
		and _joueur.assaut.essai, "/epreuve 4 l'ouvre quand même, et la partie devient un essai : %s" % dit)
	Commandes.executer("/epreuve 1")
	await _secondes(0.2)
	_verifier(_joueur.assaut.epreuve["rang"] == 1 and _balises().size() == 1, "/epreuve 1 : un seul coin ouvert à la fois")
	Commandes.executer("/epreuve alerte")
	_verifier(absf(_epreuves.temps_restant() - 1.0) < 0.1, "/epreuve alerte : plus qu'une seconde")
	_joueur.assaut.nouvelle_partie()
	await _secondes(0.2)
	_verifier(not _epreuves.ouverte() and _balises().is_empty(), "partie neuve : plus rien du coin")
	change_scene_to_file(Cartes.ACCUEIL)
	for i in 60:
		await process_frame
	_verifier(not Commandes.existe("epreuve"), "carte quittée : la commande s'en va")
