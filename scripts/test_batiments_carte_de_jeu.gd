extends "res://scripts/test_ennemis_dans_les_tours.gd"
## Le donjon et la tour de guet de la carte de jeu (#252) : les ennemis y entrent et
## montent jusqu'aux toits, le héros n'y est à l'abri nulle part. Ni tremplin, ni coffre
## personnel. Jeanzantest garde ses bâtiments ouverts où les ennemis n'entrent pas.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_batiments_carte_de_jeu.gd
## Code de sortie 1 si un test échoue.
## À pied et la porte : test_donjon_ouvert.gd, test_tour_ouverte.gd. Le canon : test_canon.gd.

const PAS := 0.4         # m entre deux points essayés
const SAUT := 1.5        # m : ce que le héros monte en sautant
const COUP := 2.0        # m : plus haut que ça, un coup ne porte plus (ennemi.gd)


func _lancer() -> void:
	print("\n-- Jeanzantest : inchangée --")
	await _ouvrir("jeanzantest")
	var ouverts := get_nodes_in_group("batiments_ouverts")
	_verifier(not Catalogue.systeme_actif(SYSTEME) and ouverts.size() == 2 and ouverts.all(func(b: Node) -> bool: return not b.ennemis_entrent),
		"deux bâtiments ouverts, les ennemis n'y entrent pas")
	_verifier(Catalogue.reglage("tremplin_donjon_hauteur_m") == 12.0 and _donjon.has_node("DonjonOuvert/Haut/Tremplin"), "son tremplin est là")
	_verifier(not current_scene.has_node("Canon") and current_scene.has_node("Essais/Canon"), "un seul canon, le sien")

	print("\n-- Carte de jeu --")
	await _ouvrir("jeu")
	_calmer()
	_ouvrir_le_journal()
	ouverts = get_nodes_in_group("batiments_ouverts")
	_verifier(ouverts.size() == 2 and ouverts.all(func(b: Node) -> bool: return b.ouvert and b.ennemis_entrent),
		"le donjon et la tour de guet sont ouverts, les ennemis y entrent")
	_verifier(get_nodes_in_group("dome_magique").is_empty() and current_scene.get_node("Chateau").scene_file_path == "res://scenes/chateau.tscn",
		"son château, sans dôme ni tours du dôme")
	_verifier(not _donjon.has_node("DonjonOuvert/Haut/Tremplin") and current_scene.find_child("CoffrePersonnel", true, false) == null,
		"ni tremplin sur le toit, ni coffre personnel")
	_verifier(current_scene.has_node("Canon"), "le canon est au sommet de la tour de guet")
	_navigation = current_scene.get_node("NavigationEnnemis")
	var lieux := _lieux_du_chateau()
	var debut := Time.get_ticks_msec()
	while Time.get_ticks_msec() - debut < 60000 and not (_navigation.batiments_prets()
			and lieux.values().all(func(l: Dictionary) -> bool: return _interieur_en_place(l["noeud"]))):
		await physics_frame
	print("MESURE lecture des bâtiments au chargement : %d ms, puis calcul en tâche de fond : %d ms" % [
		_navigation.duree_dedans_ms, _navigation.duree_calcul_dedans_ms])
	for nom: String in lieux:
		await _tester_batiment(nom, lieux[nom])
		await _tester_aucun_abri(nom, lieux[nom])
	await _tester_en_groupe(lieux["Tour_Guet"])
	await _tester_tireur(lieux["Tour_Guet"])
	await _tester_chute()
	_finir()


## Partout où le héros tient debout sur le toit et ses créneaux, en sautant de proche en
## proche : un ennemi vient assez près pour le frapper.
func _tester_aucun_abri(nom: String, lieu: Dictionary) -> void:
	print("\n-- %s : aucun abri en haut --" % nom)
	var noeud: Node3D = lieu["noeud"]
	var toit: Vector3 = noeud.to_local(lieu["buts"].values()[-1])
	var bas: float = noeud.to_local(lieu["buts"].values()[2]).y - 0.5
	var e := _creer()
	e.set_physics_process(false)
	var portee: float = e.portee_attaque
	e.free()
	var espace := _joueur.get_world_3d().direct_space_state
	var places: Array[Vector3] = []  # repère du bâtiment
	for i in range(-25, 26):
		for j in range(-25, 26):
			var x := i * PAS
			var z := j * PAS + (toit.z if nom == "Tour_Guet" else 0.0)
			var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(noeud.to_global(Vector3(x, 32, z)),
				noeud.to_global(Vector3(x, bas, z)), 5, [_joueur.get_rid()]))
			if not touche.is_empty() and touche["normal"].y > 0.7 \
					and root.get_node("Sauvegarde").position_valide(_joueur, touche["position"] + Vector3.UP * 0.05):
				places.append(noeud.to_local(touche["position"]))
	var atteints := {}  # place -> vrai si le héros y va à pied ou en sautant
	var a_voir: Array[Vector3] = [places.reduce(func(a: Vector3, b: Vector3) -> Vector3: return a if a.distance_to(toit) < b.distance_to(toit) else b)]
	atteints[a_voir[0]] = true
	while not a_voir.is_empty():
		var ici: Vector3 = a_voir.pop_back()
		for place in places:
			if not atteints.has(place) and place.y - ici.y < SAUT and Vector2(place.x - ici.x, place.z - ici.z).length() < 1.3:
				atteints[place] = true
				a_voir.append(place)
	var abris: Array = []
	var plus_haut := -INF
	for place: Vector3 in atteints:
		plus_haut = maxf(plus_haut, place.y)
		var la := noeud.to_global(place)
		var route: PackedVector3Array = _navigation.chemin(lieu["buts"].values()[0], la)
		var ecart := la - route[-1]
		if Vector2(ecart.x, ecart.z).length() > portee or ecart.y >= COUP:
			abris.append("%s (à %.1f m, %.1f m plus haut)" % [place.snappedf(0.1), Vector2(ecart.x, ecart.z).length(), ecart.y])
	print("MESURE %s : %d places debout en haut, %d où l'on va, la plus haute à %.1f m du sol ; coups portés à %.1f m" % [
		nom, places.size(), atteints.size(), plus_haut, portee])
	print("MESURE %s : %d places à pied hors de portée %s" % [nom, abris.size(), abris.slice(0, 6)])
	_verifier(atteints.size() > 40, "on se déplace en haut")
	await _tester_glissade(nom, noeud, lieu["buts"].values()[0], places, portee)
	await physics_frame


## Partout où l'on tient debout en haut, à pied, en sautant ou par les airs : là où aucun
## ennemi ne peut frapper, le héros glisse jusqu'à un endroit où on l'atteint.
func _tester_glissade(nom: String, noeud: Node3D, depart: Vector3, places: Array[Vector3], portee: float) -> void:
	var hors := places.filter(func(p: Vector3) -> bool: return _hors_d_atteinte(noeud.to_global(p), depart, portee))
	var essayees := 0
	var restees: Array = []
	var plus_long := 0.0
	var pas := maxi(hors.size() / 40, 1)
	for k in range(0, hors.size(), pas):
		_poser(noeud.to_global(hors[k]) + Vector3.UP * 0.05)
		essayees += 1
		var images := 0
		while images < 8 * 60:
			await physics_frame
			images += 1
			if images % 15 == 0 and _joueur.is_on_floor() and not _hors_d_atteinte(_joueur.global_position, depart, portee):
				break
		plus_long = maxf(plus_long, images / 60.0)
		if images >= 8 * 60:
			restees.append("%s -> %s" % [hors[k].snappedf(0.1), noeud.to_local(_joueur.global_position).snappedf(0.1)])
	_verifier(restees.is_empty(), "%s : %d places hors d'atteinte, %d essayées ; il en part toujours, en %.1f s au plus %s" % [
		nom, hors.size(), essayees, plus_long, restees.slice(0, 8)])



func _hors_d_atteinte(la: Vector3, depart: Vector3, portee: float) -> bool:
	var route: PackedVector3Array = _navigation.chemin(depart, la)
	var ecart := la - route[-1]
	return Vector2(ecart.x, ecart.z).length() > maxf(portee, 2.0) or ecart.y >= COUP


## Du plus haut créneau du donjon jusqu'à la cour : sur cette carte, tomber ne blesse pas.
func _tester_chute() -> void:
	print("\n-- Tomber du toit --")
	var personnage: Personnage = root.get_node("Joueur").personnage
	personnage.invulnerable = false
	personnage.restaurer_tout()
	_choisir_donjon()
	_poser(_monde(0, 26.0, 13.0))
	for i in 600:
		await physics_frame
		if _joueur.is_on_floor():
			break
	await physics_frame
	_verifier(not Catalogue.systeme_actif("degats_de_chute") and personnage.obtenir_pv() == personnage.obtenir_pv_max(),
		"tombé de 26 m dans la cour : %d points de vie sur %d" % [personnage.obtenir_pv(), personnage.obtenir_pv_max()])
	personnage.invulnerable = true


func _choisir_donjon() -> void:
	_donjon = current_scene.get_node("Chateau/Donjon")
