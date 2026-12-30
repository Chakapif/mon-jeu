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
const LARGES := ["gardien_yeti", "gardien_elementaire"]  # un bond, des boules : pas dans une clairière étroite

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	_les_interrupteurs()
	_les_reglages()
	await _ouvrir_la_carte()
	await _les_chemins()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _ouvrir_la_carte() -> void:
	change_scene_to_file(Cartes.CARTES["jeanzantest"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.has_node("Vagues"):
			break


func _les_interrupteurs() -> void:
	print("\n-- Allumé sur Jeanzantest, éteint partout ailleurs --")
	for carte in ["jeu", "essai"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier(not Epreuves.actif() and not Catalogue.systeme_actif("reveil_blanc"), "%s : ni coin ni réveil" % Cartes.CARTES[carte]["nom"])
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	_verifier(Epreuves.actif() and Catalogue.systeme_actif("reveil_blanc"), "Jeanzantest : allumés")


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
