extends SceneTree
## =============================================================================
## test_tirage_gardiens.gd — Qui garde quelle île, et chacun sur chaque île
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tirage_gardiens.gd
## Carte d'essai : un tirage par partie, sans doublon, gardé dans la sauvegarde. Les
## autres cartes n'en ont pas. N'écrit que dans un fichier à part.

const Cartes := preload("res://scripts/cartes.gd")
const Joueur := preload("res://scripts/joueur.gd")
const Realistes := preload("res://scripts/gardiens_realistes.gd")
const FICHIER := "user://test_tirage_gardiens.json"
const ILES := [0, 1, 2, 3, 4, 5]

var _echecs := 0
var _iles: Node3D
var _gardiens: Node3D
var _joueur: CharacterBody3D
var _sauvegarde: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_sauvegarde = root.get_node("Sauvegarde")
	_sauvegarde.chemin = FICHIER
	print("\n-- Le tirage --")
	_le_tirage()
	for carte: String in ["jeu", "jeanzantest"]:
		print("\n-- %s --" % carte)
		await _ouvrir(carte)
		_sauvegarde.lieux = {}
		await _installer_les_iles()
		# La carte de jeu n'a pas de gardiens du tout.
		_verifier((_gardiens == null or _gardiens.tirage.is_empty()) and _sauvegarde.lieux.is_empty(), "aucun tirage, rien dans la partie")
	print("\n-- Carte d'essai --")
	await _ouvrir("essai")
	await _la_partie()
	await _chacun_partout()
	for suffixe: String in ["", ".precedent"]:
		DirAccess.remove_absolute(FICHIER + suffixe)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _le_tirage() -> void:
	var places: Array = JSON.parse_string(FileAccess.get_file_as_string(Realistes.CHEMIN))["emplacements"]
	var doubles := 0
	var refuses := 0
	var vus := {}
	for i in 3000:
		var pour := Realistes.tirer(places, ILES)
		var uniques := {}
		for ile: String in pour:
			uniques[pour[ile]] = true
			vus[ile + pour[ile]] = vus.get(ile + pour[ile], 0) + 1
		doubles += int(uniques.size() != 6 or pour.size() != 6)
		refuses += int(not Realistes.bon_tirage(pour, places, ILES))
	_verifier(doubles == 0, "3000 tirages : toujours six créatures différentes")
	_verifier(refuses == 0, "tous acceptés à la relecture")
	_verifier(vus.size() == 36 and vus.values().min() > 380 and vus.values().max() < 620,
		"chacune passe sur chaque île (de %d à %d fois, 500 attendues)" % [vus.values().min(), vus.values().max()])

	# Réglages changés à la main : une île choisie, une place vide, moins de créatures que d'îles.
	var choisie := places.duplicate(true)
	choisie[1]["ile"] = 4.0
	choisie[2]["gardien"] = ""
	var fautes := 0
	for i in 500:
		var pour := Realistes.tirer(choisie, ILES)
		var fois := {}
		for id: String in pour.values():
			fois[id] = fois.get(id, 0) + 1
		fautes += int(pour["4"] != choisie[1]["gardien"] or fois[choisie[1]["gardien"]] != 1
			or fois.values().max() > 2 or not Realistes.bon_tirage(pour, choisie, ILES))
	_verifier(fautes == 0, "une île choisie est respectée, une place vide ne sert pas")

	var bon := Realistes.tirer(places, ILES)
	var double := bon.duplicate()
	double["0"] = double["1"]
	var inconnu := bon.duplicate()
	inconnu["3"] = "gardien_disparu"
	var court := bon.duplicate()
	court.erase("5")
	var acceptes := 0
	for pour: Dictionary in [{}, double, inconnu, court]:
		acceptes += int(Realistes.bon_tirage(pour, places, ILES))
	_verifier(acceptes == 0, "vide, double, inconnu ou incomplet : refusé")


func _la_partie() -> void:
	_sauvegarde.lieux = {"autre_lieu": {"etape": "vu", "memoire": {}}}  # une ancienne partie, sans tirage
	await _installer_les_iles()
	var premier: Dictionary = _gardiens.tirage.duplicate()
	_verifier(premier.size() == 6 and _sauvegarde.lieux.has("autre_lieu"), "ancienne partie : un tirage, rien de perdu")
	_verifier(_sauvegarde.sauvegarder(_joueur.global_position, root.get_node("Joueur")), "partie écrite")
	_sauvegarde.lieux = {}
	var autre := Joueur.new()
	var relue: Dictionary = _sauvegarde.charger(autre)
	autre.free()
	_verifier(relue["reussite"] and _sauvegarde.lieux.has("autre_lieu"), "partie relue")
	await _installer_les_iles()
	_verifier(_gardiens.tirage == premier, "le même tirage après un rechargement %s" % [premier.values()])

	var differents := 0
	for i in 5:
		_sauvegarde.lieux = {}  # ce que fait la mort qui fait tout perdre
		differents += int(Realistes.tirage_de_la_partie(ILES, _sauvegarde, root.get_node("Debug")) != premier)
	_verifier(differents >= 3, "nouvelle partie : un autre tirage (%d fois sur 5)" % differents)

	var sortis := []
	var prevus := []
	for ile: int in ILES:
		_gardiens.ile = ile
		sortis.append(_gardiens.tirer())
		prevus.append(premier[str(ile)])
	_gardiens.ile = -1
	_verifier(sortis == prevus, "chaque île fait sortir la sienne")


# Les 36 cas : elle arrive, se bat contre un joueur qui bouge, et meurt sur son île.
func _chacun_partout() -> void:
	print("\n-- Chacune sur chaque île --")
	var tous: Dictionary = _gardiens.reglages["monstres"]
	for id: String in tous:
		var ennuis := []
		for ile: int in ILES:
			var ennui := await _un_combat(id, tous[id], ile)
			if ennui != "":
				ennuis.append("île %d : %s" % [ile, ennui])
		_verifier(ennuis.is_empty(), "%s : les six îles %s" % [id, ennuis])
	_gardiens.reglages["monstres"] = tous


func _un_combat(id: String, reglage: Dictionary, ile: int) -> String:
	_gardiens.reglages["monstres"] = {id: reglage}
	_gardiens.dernier = ""
	var centre: Vector3 = _iles.to_global(_iles.centre(ile))
	var rayon: float = _iles.positions[ile].w
	_joueur.global_position = centre + Vector3(0.0, 0.2, rayon * 0.5)
	_joueur.velocity = Vector3.ZERO
	_gardiens.reinitialiser()  # le héros déjà parti : sinon le portail s'ouvre sur l'île d'avant
	await _images(5)
	for i in 600:
		await physics_frame
		if _gardiens.gardien != null and _gardiens.gardien.actif:
			break
	var bete: Node3D = _gardiens.gardien
	if bete == null or bete.donnees["id"] != id or _gardiens.ile != ile:
		return "elle n'est pas venue"
	var annonces := 0
	var en_cours := false
	var ennui := ""
	for i in 540:  # neuf secondes : le temps d'un combat
		var tour := i / 60.0 * 0.9
		_joueur.global_position = centre + Vector3(cos(tour), 0.0, sin(tour)) * rayon * (0.35 + 0.3 * sin(tour * 0.7)) + Vector3.UP * 0.05
		_joueur.velocity = Vector3.ZERO
		await physics_frame
		annonces += int(not en_cours and not bete.zones.is_empty())
		en_cours = not bete.zones.is_empty()
		var ecart := bete.global_position - centre
		if Vector2(ecart.x, ecart.z).length() > rayon - bete.marge_bord + 0.05:
			ennui = "elle sort de l'île"
		if absf(ecart.y) > 0.1 and bete.reglage["attaque"] != "saut":
			ennui = "elle quitte le sol (%.1f m)" % ecart.y
	if annonces < 2:
		ennui = "%d attaque(s) en neuf secondes" % annonces
	bete.subir_degats(bete.pv_max * 2)
	await _images(100)
	if not is_instance_valid(bete) or bete.est_vivant() or absf(bete.global_position.y - centre.y) > 0.1:
		ennui = "son corps n'est pas resté sur l'île"
	if _gardiens.barrieres[ile][0].fermee:
		ennui = "le pont reste fermé"
	return ennui


# Des îles à elles, sans le reste des combats.
func _installer_les_iles() -> void:
	for nom in ["EvenementManche", "Essais/EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis", "BulleEnnemis"]:
		var noeud := current_scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	if is_instance_valid(_iles):
		_iles.free()
	_joueur = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.invulnerable = true
	_iles = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	_iles.au_chargement = true
	current_scene.add_child(_iles)
	while not _iles.presentes:
		await physics_frame
	await _images(10)
	_gardiens = _iles.get_node_or_null("Gardiens")


func _ouvrir(carte: String) -> void:
	var avant := current_scene
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant \
				and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	await _images(10)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
