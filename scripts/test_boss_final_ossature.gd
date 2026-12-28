extends SceneTree
## Le combat final du début à la fin, avec les mannequins de l'ossature.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_ossature.gd
## Code de sortie 1 si un test échoue.

const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const Fantomes := preload("res://scripts/boss_final/ossature/fantomes.gd")
const FantomeSimple := preload("res://scripts/boss_final/ossature/fantome_simple.gd")
const Regles := preload("res://scripts/boss_final/ossature/regles_combat.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Accueil := preload("res://scripts/accueil.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Etape := CombatFinal.Etape
const TOUS := ["air", "eau", "feu", "terre", "foudre"]
const SAUVEGARDE := "user://test_boss_final.json"

var _monde: Node
var _joueur: CharacterBody3D
var _combat: Node
var _personnage: Personnage
var _boss: CombatFinal
var _echecs := 0
var _journal: JournalEssai
var _vrai_journal: Node
var _ecart := 0.0  # entre deux fantômes, à la fin


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _secondes(duree: float) -> void:
	for i in maxi(roundi(duree * 60.0), 1):
		await physics_frame
	await process_frame


# Attend une étape, au plus [param limite] secondes.
func _attendre(etape: Etape, limite := 15.0) -> bool:
	for i in roundi(limite * 60.0):
		if _boss.etape == etape:
			return true
		await physics_frame
	return _boss.etape == etape


func _presque(a: float, b: float, ecart := 0.01) -> bool:
	return absf(a - b) <= ecart


# Le journal de partie (--debug), le temps d'une vérification.
class JournalEssai extends Node:
	var lignes := []

	func info(categorie: String, message: String) -> void:
		lignes.append("[%s] %s" % [categorie, message])


func _ecouter_le_journal() -> void:
	_journal = JournalEssai.new()
	_vrai_journal = root.get_node("Debug").module("log")
	root.get_node("Debug")._modules["log"] = _journal


# Les phrases prévues depuis _ecouter_le_journal() : « air/chute_1 ».
func _fin_d_ecoute() -> Array:
	root.get_node("Debug")._modules["log"] = _vrai_journal
	var debut := "[boss final] voix prévue : "
	var phrases := _journal.lignes.filter(func(ligne: String) -> bool: return ligne.begins_with(debut)).map(
		func(ligne: String) -> String: return ligne.trim_prefix(debut))
	_journal.free()
	return phrases


# La partie écrite, ou {} s'il ne reste que le coffre.
func _partie_ecrite() -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(SAUVEGARDE))
	return lu.get("partie", {}) if lu is Dictionary else {}


func _au_portail() -> String:
	var etiquette: Label = _joueur.get_node("Ciblage")._cadre.etiquette_message
	return etiquette.text if etiquette.visible else ""


func _part() -> float:
	return float(_boss.sorcier.personnage.obtenir_pv()) / _boss.sorcier.personnage.obtenir_pv_max()


func _lancer() -> void:
	# Avec « -- --carte » : seulement la fin, sur la vraie carte d'essai.
	if OS.get_cmdline_user_args().has("--carte"):
		Catalogue.choisir_reglages("essai")
		Catalogue.forcer_systeme("boss_final", true)
	else:
		_regles()
		await _petit_monde()
		await _tout_le_combat()
		await _echecs_du_chrono()
		_mannequins()
		await _chutes()
		await _bonus()
		await _arme()
		_monde.free()
	await _carte_d_essai()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Le compte, sans aucune scène -------------------------------------------------

func _regles() -> void:
	print("\n-- Le compte des éléments --")
	var regles := Regles.new()
	var debuts := []
	var fins := []
	var tailles := []
	for element in TOUS:
		_verifier(regles.suivant() == element, "phase %d : on va chercher « %s »" % [regles.phase() + 1, element])
		debuts.append(roundi(regles.debut() * 100))
		fins.append(roundi(regles.fin() * 100))
		tailles.append(snappedf(regles.taille(), 0.01))
		regles.poser(element)
	tailles.append(snappedf(regles.taille(), 0.01))
	_verifier(debuts == [100, 80, 60, 40, 20] and fins == [80, 60, 40, 20, 0], "barrières à %s %%" % [fins])
	_verifier(tailles == [2.0, 3.0, 4.5, 6.75, 10.13, 15.19], "taille : %s m" % [tailles])
	_verifier(regles.complet() and regles.fin() == 0.0, "les cinq posés : plus rien à chercher")
	_verifier(Regles.new().echouer() == "", "aucun élément posé : l'échec tue")
	# Toutes les suites d'un ou deux échecs, à toutes les phases, jusqu'au bout.
	var justes := true
	var essais := 0
	for depart in range(1, 5):
		for premier in depart:
			for second in range(-1, depart - 1):
				essais += 1
				justes = justes and _suite_juste(depart, premier, second)
	_verifier(justes, "un ou deux échecs, à chaque phase, quel que soit l'élément perdu : %d suites justes" % essais)
	var vus := {}
	for i in 200:
		regles.aller_a(4)
		vus[regles.echouer()] = true
	_verifier(vus.size() == 4 and not vus.has("foudre"), "l'élément perdu est tiré au hasard parmi ceux posés")


# [param second] : -1, un seul échec.
func _suite_juste(depart: int, premier: int, second: int) -> bool:
	var regles := Regles.new()
	regles.aller_a(depart)
	var barriere := regles.fin()
	for rang in [premier, second]:
		if rang < 0:
			continue
		var avant := regles.taille()
		var perdu: String = regles.poses[rang]
		regles.retirer(perdu)
		# Il regagne un cinquième et se retrouve pile à une barrière, un cran plus petit.
		if not _presque(regles.fin(), barriere + 0.2, 0.0001) or not _presque(regles.taille() * 1.5, avant, 0.0001):
			return false
		barriere = regles.fin()
	if second < 0 and regles.suivant() != TOUS[premier]:
		return false  # un seul échec : on retourne à l'élément perdu
	while not regles.complet():
		var cherche := regles.suivant()
		var rang_cherche := TOUS.find(cherche)
		# La clé du passage (l'élément d'avant) est toujours là.
		if rang_cherche > 0 and not TOUS[rang_cherche - 1] in regles.poses:
			return false
		regles.poser(cherche)
	return regles.poses.size() == 5 and regles.fin() == 0.0


# --- Un petit monde : le joueur et le combat, sans carte ----------------------------

func _petit_monde() -> void:
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("boss_final", true)
	# Sans carte à recharger ; la mort où l'on perd tout est jouée à la fin.
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.get_node("Joueur").reinitialiser()
	_personnage = root.get_node("Joueur").personnage
	_monde = Node3D.new()
	root.add_child(_monde)
	current_scene = _monde
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(100, 1, 100)
	sol.add_child(forme)
	sol.position.y = -0.5
	_monde.add_child(sol)
	_joueur = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_joueur)
	_joueur.global_position = Vector3(3, 0.1, 4)
	_combat = _joueur.get_node("CombatJoueur")
	_boss = CombatFinal.new()
	_boss.mannequins = true  # les vraies plateformes ont leurs propres tests
	_monde.add_child(_boss)
	await _secondes(0.3)


# Le Sorcier ne se bat plus : le test décide seul.
func _calmer() -> void:
	_boss.sorcier.set_physics_process(false)
	_boss.fantomes.set_physics_process(false)


# Le Sorcier posé 5 m devant nous : [Tab le prend, un sort à distance le prend].
func _se_vise() -> Array:
	var place := _boss.sorcier.global_position
	_boss.sorcier.global_position = _joueur.global_position + _joueur.knight.global_basis.z * 5.0
	var sort := {"effet": "projectile", "portee": 30.0}
	var vus := [_boss.sorcier in _joueur.get_node("Ciblage")._candidats(),
		_combat._ennemi_le_plus_proche(sort) == _boss.sorcier]
	_boss.sorcier.global_position = place
	return vus


# [la minicarte se voit, la grande carte s'ouvre]
func _cartes_a_l_ecran() -> Array:
	var monde := _joueur.get_parent()
	var grande: Node = monde.get_node("Carte")
	grande.ouvrir()
	var vues := [monde.get_node("Minimap/ZoneMinimap").is_visible_in_tree(), grande.est_ouverte()]
	grande.fermer()
	return vues


func _vers_la_barriere() -> void:
	_personnage.restaurer_tout()
	_boss.sorcier.subir_degats(9999999)
	await _attendre(Etape.BARRIERE, 1.0)


func _prendre_le_passage() -> void:
	OutilsJoueur.poser(_joueur, Transform3D(Basis.IDENTITY, _boss.passage.global_position + Vector3.UP * 0.1))
	await _attendre(Etape.PLATEFORME, 1.0)
	_verifier(not _boss.dalle.is_visible_in_tree(), "sur la plateforme, rien du Néant ne se voit")


func _finir_la_plateforme() -> void:
	_boss.plateforme.mannequin.subir_degats(9999999)
	await _secondes(0.1)
	OutilsJoueur.poser(_joueur, _boss.plateforme.autel.global_transform.translated(Vector3(0, 0, 2)))
	_boss.plateforme.autel.toucher(_joueur)
	await _attendre(Etape.RETOUR, 1.0)
	_verifier(_boss.dalle.is_visible_in_tree(), "au retour, le Néant est là")


# Quand les cinq fantômes sont arrivés autour du Sorcier : les deux plus proches.
func _mesurer_le_cercle() -> void:
	while _boss.etape != Etape.FIN:
		await physics_frame
	await _secondes(1.2 * 5 + 0.3)
	_ecart = INF
	for un: String in TOUS:
		for autre: String in TOUS:
			if un != autre:
				_ecart = minf(_ecart, _boss.fantomes.de(un).global_position.distance_to(_boss.fantomes.de(autre).global_position))


func _tout_le_combat() -> void:
	print("\n-- Du portail à la dernière arme --")
	for scene in ["minimap", "carte"]:
		_joueur.get_parent().add_child(load("res://scenes/%s.tscn" % scene).instantiate())
	_verifier(_cartes_a_l_ecran() == [true, true], "avant le combat, la minicarte et la grande carte sont là")
	_joueur.get_node("../Carte").ouvrir()
	_boss.entrer()
	await _secondes(0.3)
	_verifier(_boss.etape == Etape.DUEL and _joueur.global_position.y > 800.0 and _joueur.is_on_floor(),
		"on arrive sur la dalle du Néant, debout (hauteur %.1f)" % _joueur.global_position.y)
	_verifier(not _joueur.get_node("../Carte").est_ouverte(), "la grande carte, restée ouverte, se ferme")
	_verifier(_cartes_a_l_ecran() == [false, false], "dans le Néant, ni minicarte ni grande carte")
	_verifier(_presque(_boss.sorcier.taille, 2.0), "le Sorcier fait 2 m")
	_verifier(_boss.sorcier.donnees["nom"] == ReglagesBossFinal.lire("ossature")["sorcier"]["nom"],
		"son nom vient des données (%s)" % _boss.sorcier.donnees["nom"])
	var sauvegarde := root.get_node("Sauvegarde")
	_verifier(sauvegarde.quitter_tue, "dès l'entrée, quitter le jeu compte comme une mort")
	_verifier(_se_vise() == [true, true], "dans le Néant, Tab et les sorts visent le Sorcier")
	_joueur.get_node("Ciblage").choisir(_boss.sorcier)
	var camera: Camera3D = _joueur.camera_rig.spring_arm.get_node("Camera3D")
	_verifier(camera.environment != null, "le ciel est noir")
	_calmer()
	var vie := _boss.sorcier.personnage.obtenir_pv_max()
	var tailles := []
	for i in 5:
		var element: String = TOUS[i]
		await _vers_la_barriere()
		_verifier(_boss.etape == Etape.BARRIERE and _presque(_part(), 0.8 - 0.2 * i, 0.002),
			"barrière à %d %% de sa vie" % roundi(_part() * 100))
		var avant := _boss.sorcier.personnage.obtenir_pv()
		_boss.sorcier.subir_degats(1000)
		_verifier(_boss.sorcier.personnage.obtenir_pv() == avant, "derrière sa barrière, rien ne le blesse")
		_verifier(_boss.passage.couleur == Color(ReglagesBossFinal.lire("ossature")["couleurs"][element])
			and _boss.chrono > 179.0, "un portail « %s » s'ouvre, 3 minutes" % element)
		await _prendre_le_passage()
		_verifier(_boss.etape == Etape.PLATEFORME and _boss.plateforme.element == element
			and _joueur.global_position.distance_to(_boss.plateforme.global_position) < 20.0,
			"on est sur la plateforme « %s »" % element)
		_verifier(camera.environment == null, "là-bas, le ciel est celui de la carte")
		_verifier(_cartes_a_l_ecran() == [false, false], "ni minicarte ni grande carte")
		_verifier(_boss.plateforme.acquis == TOUS.slice(0, i), "elle sait ce qui est posé")
		_verifier(_joueur.get_node("Ciblage").cible_actuelle() == null and _se_vise() == [false, false],
			"le Sorcier n'est plus la cible, et ni Tab ni un sort ne le reprennent")
		_verifier(not _boss.plateforme.autel.toucher(_joueur), "l'autel est scellé tant que le miniboss vit")
		await _finir_la_plateforme()
		_verifier(_boss.etape == Etape.RETOUR and element in _boss.bonus.donnes(), "l'autel donne son bonus et ramène")
		_personnage.restaurer_tout()
		await _secondes(1.3)
		_verifier(element in _boss.dalle.poses() and element in _boss.regles.poses, "l'élément est dans le décor")
		await _secondes(3.2)
		_combat._recharges.clear()
		var pv := _personnage.obtenir_pv()
		var pare := i != 2  # la troisième est ratée
		if pare:
			_lever_le_bouclier()
		await _attendre(Etape.DERNIER_DUEL if i == 4 else Etape.A_TERRE, 2.0)
		if pare:
			_verifier(_personnage.obtenir_pv() == pv, "explosion parée : rien perdu")
		else:
			_verifier(pv - _personnage.obtenir_pv() == ceili(_personnage.obtenir_pv_max() * 0.25)
				and _boss.punitions.en_cours(_joueur), "explosion ratée : punition majeure (25 %)")
		_boss.punitions.tout_lever()
		OutilsJoueur.relever(_joueur)
		_verifier(_boss.fantomes.elements() == TOUS.slice(0, i + 1), "%d fantôme(s) à ses côtés" % (i + 1))
		await _secondes(0.1)
		tailles.append(snappedf(_boss.sorcier.taille, 0.1))
		if i < 4:
			_verifier(_boss.etape == Etape.A_TERRE and _boss.sorcier.touchable and not _boss.sorcier.se_bat,
				"il est à terre, on peut frapper")
			await _secondes(9.7)
			_verifier(_boss.etape == Etape.A_TERRE, "encore à terre à 9,8 s")
			await _secondes(0.6)
			_verifier(_boss.etape == Etape.DUEL and _boss.sorcier.se_bat, "puis il se relève")
	_verifier(str(tailles) == str([3.0, 4.5, 6.8, 10.1, 15.2]), "il grandit de 50 %% à chaque fois : %s m" % [tailles])
	_verifier(_presque(_boss.fantomes.intervalle(), 4.0), "cinq fantômes : une attaque toutes les 4 s, 20 s chacun")

	print("\n-- Le dernier duel --")
	_verifier(_boss.sorcier.personnage.obtenir_pv() == 1 and _boss.examen.ouvert(), "à 0 %, il ne tient plus qu'à un fil : l'examen s'ouvre")
	_boss.sorcier.subir_degats(roundi(_boss.examen.seuil * 0.6))
	await _secondes(10.2)
	_verifier(_boss.etape == Etape.DERNIER_DUEL and _boss.sorcier.est_vivant(), "raté : il tient encore")
	await _secondes(3.0)
	_verifier(_boss.examen.ouvert() and _boss.examen.avance() > 0.55, "10 s de plus, les coups déjà donnés comptent")
	_mesurer_le_cercle()  # pendant la suite
	var niveau := _personnage.obtenir_niveau()
	_verifier(sauvegarde.quitter_tue, "jusqu'au bout du dernier duel, quitter tue")
	_ecouter_le_journal()
	var ciblage := _joueur.get_node("Ciblage")
	ciblage.choisir(_boss.sorcier)
	var designe: bool = ciblage.cible_actuelle() == _boss.sorcier
	_boss.sorcier.subir_degats(roundi(_boss.examen.seuil * 0.6))
	_verifier(await _attendre(Etape.FIN, 1.0), "seuil passé : il tombe aussitôt")
	await _secondes(0.3)
	_verifier(designe and ciblage.cible_actuelle() == null and not ciblage._cadre.cadre.visible,
		"sa barre de vie part aussitôt, sans attendre les fantômes")
	await _secondes(1.3 * 5 + 4.2)
	var appels := _fin_d_ecoute()
	_verifier(appels == ["foudre/appel_1", "terre/appel_1", "feu/appel_1", "eau/appel_1", "air/appel_1"],
		"l'appel de chaque esprit à son miniboss est noté au journal : %s" % [appels])
	_verifier(not _boss.sorcier.est_vivant() and _boss.fantomes.elements().is_empty(), "ses fantômes l'ont emporté")
	_verifier(_personnage.obtenir_niveau() == niveau, "sa mort ne rapporte aucun niveau")
	_verifier(not sauvegarde.quitter_tue, "vaincu : quitter le jeu ne coûte plus rien")
	_verifier(_boss.bonus.donnes().is_empty(), "les bonus s'arrêtent")
	_verifier(_boss._armes.size() == 6, "six armes au choix")
	_verifier(_ecart > 5.0, "ses cinq fantômes étaient en cercle autour de lui : %.1f m entre deux voisins" % _ecart)
	_verifier(vie == _boss.sorcier.personnage.obtenir_pv_max(), "sa vie totale n'a pas bougé")
	var fini := [null]
	_boss.termine.connect(func(gagne: bool) -> void: fini[0] = gagne, CONNECT_ONE_SHOT)
	var socle: Node3D = _boss._armes[1]
	OutilsJoueur.poser(_joueur, socle.global_transform.translated(Vector3(0, 0, 2)))
	socle.toucher(_joueur)
	await _secondes(0.3)
	var sac: Inventaire = root.get_node("Joueur").inventaire
	var prises := sac.vers_dictionnaire().keys().filter(func(cle: String) -> bool: return "_neant" in cle)
	_verifier(fini[0] == true and str(prises).contains("hache_neant:legendaire"), "une seule arme, légendaire : %s" % [prises])
	_verifier(not _boss.en_cours() and _boss.dalle == null and _joueur.global_position.distance_to(Vector3(3, 0, 4)) < 2.0,
		"retour d'où l'on est venu, le Néant a disparu")
	_verifier(camera.environment == null, "le ciel est rendu")
	_verifier(_cartes_a_l_ecran() == [true, true], "la victoire rend la minicarte et la grande carte")


func _lever_le_bouclier() -> void:
	for id: String in _personnage.sorts.obtenir_barre():
		if Catalogue.obtenir_capacite(id).get("effet", "") == "blocage":
			_combat._recharges.erase(id)
			_combat.lancer(id)
			return


# --- Le Sorcier finit son sort ---------------------------------------------------------

func _echecs_du_chrono() -> void:
	print("\n-- Le chrono fini --")
	_boss.essai.commencer()
	_boss.aller_a_la_phase(3)
	_calmer()
	await _secondes(0.2)
	_verifier(_boss.regles.poses == ["air", "eau"] and _presque(_part(), 0.6) and _presque(_boss.sorcier.taille, 4.5),
		"phase 3 : air et eau posés, 60 % de vie, 4,5 m")
	await _vers_la_barriere()
	await _prendre_le_passage()
	_boss.regles.tirage.seed = _graine_pour(2, 0)
	var perdus := []
	_boss.element_detruit.connect(func(element: String) -> void: perdus.append(element))
	_ecouter_le_journal()
	_boss.chrono = 0.05
	await _secondes(1.8)
	var voix := _fin_d_ecoute()
	_verifier(voix == ["air/detruit_1"], "la dernière phrase de son esprit est notée au journal : %s" % [voix])
	_verifier(perdus == ["air"] and _boss.etape == Etape.BARRIERE, "l'air est détruit, il remet sa barrière aussitôt")
	_verifier(_presque(_part(), 0.6) and _presque(_boss.sorcier.taille, 3.0, 0.05), "20 % de vie en plus (60 %), un cran plus petit (3 m)")
	_verifier(_boss.plateforme == null and _joueur.global_position.y > 800.0 and _boss.dalle.is_visible_in_tree(),
		"on est revenu dans le Néant, et il se voit")
	_verifier(_boss.chrono > 175.0 and _boss.regles.suivant() == "air", "nouveau chrono, et l'air à refaire")
	_verifier(not root.get_node("Sauvegarde").quitter_tue, "un essai ne met jamais la marque")
	_verifier(_boss.bonus.donnes() == ["eau"] and _boss.fantomes.elements() == ["eau"] and _boss.dalle.poses() == ["eau"]
		and _boss.punitions.acquis == ["eau"], "bonus, fantôme, esprit et décor de l'air sont perdus")
	_verifier(_presque(_joueur.vitesse, Catalogue.reglage("vitesse_joueur"), 0.001), "la vitesse est redevenue normale")
	# Second échec : l'eau part aussi, il ne reste rien.
	_boss.chrono = 0.05
	await _secondes(1.8)
	_verifier(perdus == ["air", "eau"] and _boss.regles.poses.is_empty() and _presque(_part(), 0.8)
		and _presque(_boss.sorcier.taille, 2.0, 0.05), "second échec : plus rien de posé, 80 %, 2 m")
	await _prendre_le_passage()
	_verifier(_boss.plateforme.element == "air" and _boss.plateforme.mannequin.est_vivant(), "la plateforme de l'air est à refaire en entier")
	await _finir_la_plateforme()
	await _secondes(4.5)
	_lever_le_bouclier()
	await _attendre(Etape.A_TERRE, 2.0)
	_verifier(_boss.regles.poses == ["air"] and _presque(_part(), 0.8), "l'air reposé, on reprend à 80 %")
	await _attendre(Etape.DUEL, 11.0)
	await _vers_la_barriere()
	_verifier(_presque(_part(), 0.6) and _boss.regles.suivant() == "eau", "à 60 %, on retourne à l'eau")

	print("\n-- Le chrono fini sans élément, pour de vrai --")
	_boss.arreter()
	await _secondes(0.2)
	_verifier(not _boss.essai.en_essai and _personnage.plancher_pv == 0, "l'essai est fini")
	_boss.entrer()
	await _secondes(0.1)
	_calmer()
	await _vers_la_barriere()
	_boss.chrono = 0.05
	await _secondes(0.2)
	_verifier(not _personnage.est_vivant(), "premier passage, aucun élément : on meurt")
	await _attendre(Etape.DEHORS, 20.0)
	await _secondes(1.5)
	_verifier(not _boss.en_cours() and _boss.dalle == null and _personnage.est_vivant(), "le Néant disparaît, retour normal du jeu")


# Une graine qui tire le rang voulu parmi « nombre ».
func _graine_pour(nombre: int, rang: int) -> int:
	var tirage := RandomNumberGenerator.new()
	for graine in 100:
		tirage.seed = graine
		if tirage.randi_range(0, nombre - 1) == rang:
			return graine
	return 0


# --- Les mannequins, même quand le vrai existe -----------------------------------------

func _mannequins() -> void:
	print("\n-- Vrais modules ou mannequins --")
	var modele := Fantome.new()
	var scene := PackedScene.new()
	scene.pack(modele)
	modele.free()
	scene.take_over_path(Fantomes.CHEMIN % "air")
	for voulus in [true, false]:
		var fantomes := Fantomes.new()
		_monde.add_child(fantomes)
		fantomes.mannequins = voulus
		fantomes.ajouter("air", Vector3.ZERO)
		_verifier((fantomes.de("air") is FantomeSimple) == voulus,
			"« mannequins » : le mannequin, toujours" if voulus else "sinon, la vraie scène dès qu'elle existe")
		fantomes.free()


# --- Tomber ------------------------------------------------------------------------------

func _chutes() -> void:
	print("\n-- Tomber de la dalle --")
	var vide := Transform3D(Basis.IDENTITY, Vector3(40, 890, 0))
	_personnage.restaurer_tout()
	_boss.essai.commencer()
	_boss.aller_a_la_phase(2)
	_calmer()
	await _secondes(0.2)
	var vie := _personnage.obtenir_pv()
	_ecouter_le_journal()
	OutilsJoueur.poser(_joueur, vide)
	await _secondes(2.0)
	var voix := _fin_d_ecoute()
	_verifier(voix == ["air/bord_1"], "la phrase du bord, pas celle des îlots : %s" % [voix])
	_verifier(_joueur.is_on_floor() and _joueur.global_position.y > 890.0 and _boss.etape == Etape.DUEL,
		"l'air posé : l'Esprit du vent nous repose au bord")
	_verifier(vie - _personnage.obtenir_pv() == ceili(_personnage.obtenir_pv_max() * 0.15), "15 % de la vie, pas plus")
	_boss.basculer_element("air")
	_calmer()
	await _secondes(0.2)
	OutilsJoueur.poser(_joueur, vide)
	await _secondes(2.0)
	_verifier(_boss.essai.en_essai and _boss.etape == Etape.DUEL and _personnage.obtenir_pv() == _personnage.obtenir_pv_max(),
		"l'air détruit, pendant un essai : la phase recommence, sans mort")
	_boss.arreter()
	await _secondes(0.2)
	_boss.entrer()
	await _secondes(0.2)
	_calmer()
	OutilsJoueur.poser(_joueur, vide)
	await _secondes(1.6)
	_verifier(not _personnage.est_vivant(), "sans l'air, dans le vrai combat : tomber tue")
	await _attendre(Etape.DEHORS, 20.0)
	await _secondes(1.5)


# --- Les bonus et l'arme ---------------------------------------------------------------------

func _bonus() -> void:
	print("\n-- Les bonus --")
	_boss.essai.commencer()
	_boss.aller_a_la_phase(1)
	_calmer()
	await _secondes(0.1)
	var bonus: Node = _boss.bonus
	var vitesse: float = _joueur.vitesse
	bonus.donner("air")
	_verifier(_presque(_joueur.vitesse, vitesse * 1.2), "air : vitesse +20 %")
	bonus.donner("terre")
	_personnage.restaurer_tout()
	var plein := _personnage.obtenir_pv()
	_combat.recevoir_degats(100)
	var avec := plein - _personnage.obtenir_pv()
	bonus.retirer("terre")
	_personnage.restaurer_tout()
	_combat.recevoir_degats(100)
	var sans := plein - _personnage.obtenir_pv()
	_verifier(_presque(avec, sans * 0.8, 1.0), "terre : %d dégâts reçus au lieu de %d" % [avec, sans])
	bonus.donner("feu")
	bonus.donner("eau")
	_personnage.definir_pv(plein / 2)
	var recus := [0]
	_boss.sorcier.blesse.connect(func(degats: int) -> void: recus[0] += degats)
	_boss.sorcier.subir_degats(100)
	_combat.coup_porte.emit(_boss.sorcier, 100)
	_verifier(recus[0] == 120, "feu : un coup de 100 en fait 120")
	_verifier(_personnage.obtenir_pv() == mini(plein / 2 + 24, plein), "eau : 20 % des dégâts reviennent en vie")
	bonus.donner("foudre")
	var sort := ""
	for id: String in _personnage.sorts.obtenir_barre():
		if Catalogue.obtenir_capacite(id).get("incantation_s", 0.0) > 0.0:
			sort = id
	_combat.sans_recharge = false
	_combat._recharges.clear()
	OutilsJoueur.poser(_joueur, _boss.dalle.global_transform.translated(Vector3(0, 0.1, 8)))
	await _secondes(0.2)
	if sort != "" and _combat.lancer(sort):
		_verifier(_presque(_combat._incantation["incantation_s"], Catalogue.obtenir_capacite(sort)["incantation_s"] * 0.8, 0.001),
			"foudre : incantation 20 %% plus courte (%s)" % sort)
		_combat.interrompre()
	else:
		_verifier(false, "un sort à incantation à essayer (« %s »)" % sort)
	bonus.tout_retirer()
	_verifier(_presque(_joueur.vitesse, vitesse) and _combat.protection == 0.0 and _combat.incantation_en_moins == 0.0,
		"retirés : tout est comme avant")

	print("\n-- De vrais coups signalés --")
	var coups := []
	_combat.coup_porte.connect(func(cible: Node3D, degats: int) -> void: coups.append([cible, degats]))
	_boss.sorcier.touchable = true
	_joueur.get_node("Ciblage").choisir(_boss.sorcier)
	OutilsJoueur.poser(_joueur, _boss.dalle.global_transform.translated(Vector3(0, 0.1, 1.5)))
	await _secondes(0.2)
	for id: String in _personnage.sorts.obtenir_barre():
		var fiche := Catalogue.obtenir_capacite(id)
		if not fiche.has("degats") or fiche.has("charges_requises"):
			continue
		_personnage.restaurer_tout()
		_combat._recharges.clear()
		coups.clear()
		var avant := _boss.sorcier.personnage.obtenir_pv()
		if not _combat.lancer(id):
			_verifier(false, "%s part" % id)
			continue
		await _secondes(float(fiche.get("incantation_s", 0.0)) + 1.5)
		var somme: int = coups.reduce(func(total: int, coup: Array) -> int: return total + coup[1], 0)
		_verifier(somme > 0 and somme == avant - _boss.sorcier.personnage.obtenir_pv(), "%s : coup signalé, %d dégâts" % [id, somme])


func _arme() -> void:
	print("\n-- L'arme du Néant --")
	var joueur := root.get_node("Joueur")
	joueur.personnage.equipement.equiper_objet("arme", "epee_neant:legendaire")
	# Plus d'attaque automatique : seul le coup du test compte.
	_joueur.get_node("Ciblage").perdre()
	OutilsJoueur.poser(_joueur, _boss.dalle.arrivee())
	_boss.sorcier.touchable = true
	var recus := []
	_boss.sorcier.blesse.connect(func(degats: int) -> void: recus.append(degats))
	await _secondes(3.0)
	recus.clear()
	_combat.coup_porte.emit(_boss.sorcier, 100)
	await _secondes(2.3)
	_verifier(recus.is_empty(), "l'ombre attend")
	await _secondes(0.4)
	_verifier(recus == [50], "2,5 s plus tard, elle refait le coup à moitié : %s" % [recus])
	joueur.personnage.equipement.equiper_objet("arme", "epee:legendaire")
	recus.clear()
	_combat.coup_porte.emit(_boss.sorcier, 100)
	await _secondes(2.8)
	_verifier(recus.is_empty(), "avec une autre arme, pas d'ombre")
	_boss.arreter()


# --- La vraie carte d'essai : le portail, la sauvegarde, les commandes ---------------------------

func _carte_d_essai() -> void:
	print("\n-- Le portail, sur la carte d'essai --")
	var auto := root.get_node("Sauvegarde")
	for suffixe in ["", ".precedent", ".tmp"]:
		if FileAccess.file_exists(SAUVEGARDE + suffixe):
			DirAccess.remove_absolute(SAUVEGARDE + suffixe)
	auto.chemin_carnet = "user://test_manches.cfg"
	await _ouvrir_la_carte()
	_verifier(_boss != null, "le système allumé, le combat est sur la carte")
	if _boss == null:
		return
	var iles: Node3D = get_first_node_in_group("iles_volantes")
	if iles == null:
		_verifier(false, "les îles volantes sont sur la carte")
		return
	iles.faire_surgir()
	for i in 1200:
		if iles.presentes:
			break
		await process_frame
	await _secondes(1.0)
	_verifier(_boss.portail == null, "sans la victoire sur le dragon volant, pas de portail")
	var evenement := get_first_node_in_group("evenement_manche")
	evenement._victoire = true
	await _secondes(1.0)
	_verifier(_boss.portail == null, "îles encore cachées : pas de portail non plus")
	evenement._presenter("iles", true)
	await _secondes(1.0)
	_verifier(_boss.portail != null and _boss.portail.ouvert, "après la victoire, le portail noir s'ouvre")
	var lieu: Vector3 = iles.to_local(_boss.portail.global_position)
	var sommet: int = iles.positions.size() - 1
	var ecart := lieu.distance_to(iles._point_tremplin())
	_verifier(ecart > 7.0 and ecart < 13.0, "à côté du tremplin, à %.1f m" % ecart)
	_verifier(lieu.distance_to(iles.centre(sommet)) < iles.positions[sommet].w - 2.0, "loin du bord de l'île")
	var plus_haute := range(sommet + 1).all(func(i: int) -> bool: return iles.positions[i].z <= iles.positions[sommet].z)
	_verifier(plus_haute, "c'est l'île la plus haute")
	var degagement: float = CombatFinal.Place._degagement(iles, sommet, lieu)
	_verifier(degagement >= 2.0, "rien ne pousse dessus (%.1f m)" % degagement)
	var fumee := _boss.portail.get_node_or_null("Fumee") as MeshInstance3D
	_verifier(fumee != null and fumee.is_visible_in_tree() and fumee.mesh.get_aabb().size.y > 300.0, "une fumée noire monte très haut au-dessus")

	print("\n-- Réservé au niveau 60 --")
	var fiche: Dictionary = ReglagesBossFinal.lire("ossature")["portail"]
	var minimum := int(fiche["niveau_min"])
	_verifier(minimum == 60 and minimum <= Catalogue.niveau_max(), "le niveau demandé existe (%d)" % minimum)
	_verifier(_au_portail() == "", "de loin, aucun message")
	var dedans := Transform3D(Basis.IDENTITY, _boss.portail.global_position + Vector3.UP * 0.3)
	_personnage.gagner_niveaux(minimum - 1 - _personnage.obtenir_niveau())
	OutilsJoueur.poser(_joueur, dedans)
	_verifier(not await _attendre(Etape.DUEL, 1.5), "au niveau %d, on n'entre pas" % _personnage.obtenir_niveau())
	_verifier(_boss.portail.is_visible_in_tree() and _boss.portail.verrouille and not _boss.portail._portail._lumiere.visible,
		"le portail reste là, éteint")
	_verifier(_au_portail() == str(fiche["texte_ferme"]) % minimum, "et le dit : « %s »" % _au_portail())
	_joueur.get_node("StatsVitales").invincible = true
	_verifier(await _attendre(Etape.DUEL, 1.5), "« Invincible » (F1) : un essai, la condition ne compte pas")
	await _secondes(0.6)
	_verifier(not auto.quitter_tue and not _partie_ecrite().has("quitter_tue"), "et quitter ne coûte rien")
	_boss.arreter()
	_joueur.get_node("StatsVitales").invincible = false
	OutilsJoueur.poser(_joueur, Transform3D(Basis.IDENTITY, _boss.sortie.origin + Vector3.UP * 0.2))
	_personnage.gagner_niveaux(1)
	await _secondes(1.2)
	_verifier(not _boss.portail.verrouille and _boss.portail._portail._lumiere.visible, "au niveau 60, il s'allume")
	_verifier(_au_portail() == fiche["texte_risque"], "devant, on est prévenu : « %s »" % _au_portail())
	OutilsJoueur.poser(_joueur, dedans)
	_verifier(await _attendre(Etape.DUEL, 2.0), "marcher dedans mène au Néant")
	_verifier(_cartes_a_l_ecran() == [false, false], "sur la vraie carte non plus, ni minicarte ni grande carte")

	print("\n-- Quitter, c'est mourir : la marque --")
	await _secondes(0.2)
	_verifier(_partie_ecrite().get("quitter_tue") == true, "la marque est écrite dès l'entrée")
	Commandes.executer("/immortel")
	await _secondes(0.7)
	_verifier(not _partie_ecrite().has("quitter_tue"), "/immortel : la marque s'en va")
	Commandes.executer("/immortel")
	await _secondes(0.7)
	_verifier(_partie_ecrite().get("quitter_tue") == true, "éteint : elle revient")
	Commandes.executer("/phase 2")
	_verifier(not _partie_ecrite().has("quitter_tue") and int(_partie_ecrite()["joueur"]["personnage"]["niveau"]) == 60,
		"un essai lancé en plein combat : la marque s'en va, la partie est gardée")
	Commandes.executer("/phase 0")
	await _secondes(0.3)
	_boss.entrer()
	await _secondes(0.2)
	_verifier(_partie_ecrite().get("quitter_tue") == true, "un nouveau vrai combat la remet")

	print("\n-- Les commandes et la sauvegarde --")
	_boss.arreter()
	await _secondes(0.3)
	_verifier(not auto.quitter_tue and not _partie_ecrite().has("quitter_tue"), "combat arrêté : plus de marque")
	_verifier(_cartes_a_l_ecran() == [true, true], "et les deux cartes reviennent")
	var retour: Vector3 = iles.to_local(_joueur.global_position)
	_verifier(iles.porte(_joueur.global_position) and _joueur.global_position.distance_to(_boss.portail.global_position) < 4.0,
		"arrêté, on revient sur l'île, devant le portail (%s, portail %s)" % [retour, lieu])
	_verifier(not auto.position_valide(_joueur, _boss.sortie.origin + Vector3.UP * 850.0),
		"le jeu fermé dans le Néant : la partie reprendra au point de départ")
	_personnage.definir_pv(_personnage.obtenir_pv_max() - 700)
	await _secondes(0.2)
	var place := _joueur.global_position
	var donnees: Dictionary = root.get_node("Joueur").vers_dictionnaire().duplicate(true)
	print("  ", Commandes.executer("/plateforme feu"))
	# L'essai commence par une vraie sauvegarde ; ensuite, plus rien.
	var fichier := FileAccess.get_file_as_string(SAUVEGARDE)
	_verifier(int(JSON.parse_string(fichier)["partie"]["joueur"]["personnage"]["niveau"]) == 60, "la partie est sauvegardée juste avant l'essai")
	await _secondes(0.3)
	_verifier(_boss.etape == Etape.PLATEFORME and _boss.plateforme.element == "feu" and _boss.regles.poses == ["air", "eau"],
		"/plateforme feu : on y est, air et eau posés")
	print("  ", Commandes.executer("/chrono"))
	var reste := _boss.chrono
	await _secondes(1.0)
	_verifier(_presque(_boss.chrono, reste), "/chrono arrête le temps")
	print("  ", Commandes.executer("/element terre"))
	await _secondes(0.2)
	_verifier("terre" in _boss.regles.poses and "terre" in _boss.dalle.poses(), "/element pose la terre")
	print("  ", Commandes.executer("/element terre"))
	await _secondes(0.2)
	_verifier(not "terre" in _boss.regles.poses, "/element, encore : la terre est détruite")
	print("  ", Commandes.executer("/phase 6"))
	await _secondes(0.2)
	_verifier(_boss.etape == Etape.DERNIER_DUEL and _presque(_boss.sorcier.taille, 15.19, 0.05), "/phase 6 : le dernier duel")
	_verifier(Commandes.executer("/phase 9").begins_with("/phase 1") and Commandes.executer("/plateforme lune").begins_with("/plateforme"),
		"une commande fausse explique")
	_combat.tuer(true)
	await _secondes(0.3)
	_verifier(_personnage.est_vivant() and _boss.etape == Etape.DERNIER_DUEL and _personnage.obtenir_pv() == _personnage.obtenir_pv_max(),
		"pendant l'essai, mourir relance la phase")
	_personnage.gagner_niveaux(3)
	root.get_node("Joueur").inventaire.gagner_pieces(5000)
	auto.demander_sauvegarde()
	await _secondes(0.3)
	_verifier(FileAccess.get_file_as_string(SAUVEGARDE) == fichier, "rien n'est écrit pendant l'essai")
	print("  ", Commandes.executer("/phase 0"))
	# Tout de suite : la vie remonte toute seule hors combat.
	var apres: Dictionary = root.get_node("Joueur").vers_dictionnaire().duplicate(true)
	await _secondes(0.3)
	var ecarts := []
	for partie in donnees:
		if str(donnees[partie]) != str(apres[partie]):
			ecarts.append("%s : %s -> %s" % [partie, donnees[partie], apres[partie]])
	_verifier(ecarts.is_empty(), "à la fin, le joueur est exactement comme avant %s" % ["\n".join(ecarts)])
	_verifier(_joueur.global_position.distance_to(place) < 1.0 and auto.actif, "à sa place, et la sauvegarde reprend")

	print("\n-- Mourir, puis quitter en plein essai --")
	Commandes.executer("/phase 2")
	await _secondes(0.2)
	root.get_node("Joueur").inventaire.gagner_pieces(777)
	change_scene_to_file("res://scenes/accueil.tscn")
	await _secondes(0.5)
	var lu = JSON.parse_string(FileAccess.get_file_as_string(SAUVEGARDE))
	_verifier(lu is Dictionary and int(lu["partie"]["joueur"]["pieces"]) == int(donnees["pieces"])
		and float(lu["partie"]["position"]["y"]) < 200.0, "carte quittée en plein essai : la vraie partie est gardée")

	print("\n-- Quitter en plein combat, puis une coupure --")
	for coupure in [false, true]:
		await _ouvrir_la_carte()
		auto.coffre.ajouter("potion_vie", 3)
		_personnage.gagner_niveaux(59)
		root.get_node("Joueur").inventaire.gagner_pieces(5000)
		_boss.entrer()
		await _secondes(0.2)
		var pendant := FileAccess.get_file_as_string(SAUVEGARDE)
		auto.conclure()
		change_scene_to_file("res://scenes/accueil.tscn")
		await _secondes(0.5)
		if coupure:  # le jeu s'est arrêté net : le fichier est resté comme pendant le combat
			var fichier_coupe := FileAccess.open(SAUVEGARDE, FileAccess.WRITE)
			fichier_coupe.store_string(pendant)
			fichier_coupe.close()
		var nom := "coupure" if coupure else "jeu quitté"
		_verifier(_partie_ecrite().get("quitter_tue") == true and Accueil.etat_sauvegarde(SAUVEGARDE).contains("mort"),
			"%s : la marque reste, l'accueil le dit (« %s »)" % [nom, Accueil.etat_sauvegarde(SAUVEGARDE)])
		var manche: int = auto._carnet().get_value("manches", "essai", 1)
		await _ouvrir_la_carte(false)
		var perdu: Node = root.get_node("Joueur")
		_verifier(_personnage.obtenir_niveau() == 1 and perdu.inventaire.pieces < 5000 and _personnage.est_vivant()
			and _joueur.global_position.y < 200.0, "%s : au retour, tout est perdu, on est au départ" % nom)
		_verifier(auto.coffre.vers_dictionnaire().has("potion_vie"), "sauf le coffre personnel")
		_verifier(_au_portail() == fiche["texte_quitte"], "et le jeu le dit : « %s »" % _au_portail())
		_verifier(int(auto._carnet().get_value("manches", "essai", 1)) == manche + 1, "une manche de plus")
		_verifier(not auto.quitter_tue and not FileAccess.get_file_as_string(SAUVEGARDE).contains("quitter_tue")
			and not FileAccess.get_file_as_string(SAUVEGARDE + ".precedent").contains("quitter_tue"),
			"la marque est effacée, même dans le secours")
		_personnage.gagner_niveaux(4)
		await _secondes(0.2)
		auto.conclure()
		await _ouvrir_la_carte(false)
		_verifier(_personnage.obtenir_niveau() == 5 and not auto.mort_en_quittant, "quitté hors du combat : rien n'est perdu")
		change_scene_to_file("res://scenes/accueil.tscn")
		await _secondes(0.5)
		DirAccess.remove_absolute(SAUVEGARDE)

	print("\n-- Mourir pour de vrai, dans le Néant --")
	await _ouvrir_la_carte()
	auto.coffre.ajouter("potion_vie", 3)
	_personnage.gagner_niveaux(5)
	root.get_node("Joueur").inventaire.gagner_pieces(5000)
	_boss.entrer()
	await _secondes(0.2)
	_calmer()
	await _vers_la_barriere()
	var carte := current_scene
	_boss.chrono = 0.05
	await _secondes(0.2)
	_verifier(not _personnage.est_vivant() and not _boss.essai.en_essai, "aucun élément posé, le chrono finit : on meurt")
	lu = JSON.parse_string(FileAccess.get_file_as_string(SAUVEGARDE))
	_verifier(int(lu["partie"]["joueur"]["personnage"]["niveau"]) == 1 and int(lu["partie"]["joueur"]["pieces"]) < 5000
		and float(lu["partie"]["position"]["y"]) < 200.0, "partie neuve aussitôt écrite, au point de départ")
	_verifier(str(lu["compte"]).contains("potion_vie"), "le coffre personnel est gardé")
	_verifier(not lu["partie"].has("quitter_tue"), "mort : pas de marque, on ne paie pas deux fois")
	for i in 1800:
		if current_scene != null and current_scene != carte and current_scene.is_node_ready():
			break
		await process_frame
	await _secondes(1.0)
	_boss = get_first_node_in_group("boss_final")
	var neuf: Node3D = current_scene.get_node("Player")
	_joueur = neuf
	_verifier(_cartes_a_l_ecran() == [true, true], "après la mort, les deux cartes sont revenues")
	_verifier(not _boss.en_cours() and _boss.portail == null and neuf.global_position.y < 200.0
		and root.get_node("Joueur").personnage.est_vivant(), "la carte est neuve : ni Néant ni portail, on est au départ")


# [param neuf] : faux, le Joueur garde ce qu'il vient de lire.
func _ouvrir_la_carte(neuf := true) -> void:
	var auto := root.get_node("Sauvegarde")
	# Les réglages d'abord : l'accueil en change, et en changer éteint ce qu'on force.
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("boss_final", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
	if neuf:
		root.get_node("Joueur").reinitialiser()
	auto.actif = false  # la partie se relit plus bas, pas à l'ouverture
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	auto.chemin = SAUVEGARDE
	auto.demarrer()
	auto.suivre(current_scene.get_node("Player"))
	await _secondes(0.5)
	_joueur = current_scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_personnage = root.get_node("Joueur").personnage
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_boss = get_first_node_in_group("boss_final")
