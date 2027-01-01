extends SceneTree
## L'arbre et le rocher diminuent à vue pendant qu'on les travaille, sur la carte d'essai :
##   godot --headless --fixed-fps 60 --path . --script res://scripts/test_recolte_diminue.gd
## Chaque coup qui n'est pas le dernier les rapetisse, en douceur ; s'arrêter les rend entiers.

const Arbres := preload("res://scripts/arbres.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Outils := preload("res://scripts/outils.gd")
## D'une image à l'autre, la taille ne change jamais de plus que cette part de ce qu'un coup
## enlève : pas d'à-coup, même quand un meilleur outil enlève plus à chaque coup.
const PART_MAX_PAR_IMAGE := 0.2

var _nb := 0
var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _lignes: Array = []


func _initialize() -> void:
	_lancer()


func _lancer() -> void:
	await process_frame
	var auto: Node = root.get_node("Sauvegarde")
	var chemin := "user://test_recolte_diminue.json"
	for fichier in [chemin, chemin + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	auto.chemin = chemin
	auto.demarrer()
	_scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(5)
	_joueur = _scene.get_node("Player")
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	while not Navigation.pour(_scene).est_prete():
		await _images(10)
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var bucheron: Node = _scene.get_node("Bucheron")
	var arbres := _scene.find_children("Tree*", "StaticBody3D", true, false).filter(func(arbre: StaticBody3D) -> bool:
		return arbre.has_node("Collision") and bucheron.taille_de(arbre) == "grand")
	arbres.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.length() < b.global_position.length())
	await _tester(bucheron, arbres.slice(0, 6), "arbre", int(bucheron.reglages["coups"]))
	await _tester(_scene.get_node("Mineur"), _scene.get_node("Essais/Rochers").get_children().slice(0, 4), "rocher",
		int(_scene.get_node("Mineur").reglages["coups"]))
	# Le meilleur outil : deux coups seulement, tout ce qui diminue part au premier.
	root.get_node("Joueur").inventaire.ajouter(Outils.cle(bucheron.outil, "cristal"))
	await _tester(bucheron, arbres.slice(0, 8), "arbre, à la hache de cristal,", 2)
	auto.actif = false
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


# Contre la face du corps, du côté des x qui montent.
func _se_placer(corps: StaticBody3D) -> bool:
	var espace := corps.get_world_3d().direct_space_state
	var loin := corps.global_position + Vector3.RIGHT * 12.0 + Vector3.UP * 0.8
	var face := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
		loin, corps.global_position + Vector3.UP * 0.8, Arbres.MASQUE, [_joueur.get_rid()]))
	if face.is_empty() or face.collider != corps:
		return false
	_joueur.global_position = face.position + Vector3.RIGHT * 0.9 + Vector3.UP * 0.3
	_joueur.velocity = Vector3.ZERO
	await _images(36)
	return true


# Le premier de [param corps] qui se laisse travailler : sa taille après chaque coup, puis
# l'abandon avant le dernier, et enfin le travail mené au bout.
func _tester(metier: Node, corps: Array, quoi: String, coups_attendus: int) -> void:
	print("\n-- Un %s diminue à chaque coup --" % quoi)
	var reste := float(metier.reglages.get("reste_avant_chute", 1.0))
	_verifier(reste > 0.3 and reste < 0.9, "le réglage dit ce qu'il en reste avant le dernier coup : %.2f" % reste)
	for c: StaticBody3D in corps:
		if not await _se_placer(c):
			continue
		_lignes.clear()
		if not metier.couper(c):
			continue
		var prevus: int = metier._coups_prevus
		_verifier(prevus == coups_attendus, "%d coups prévus" % prevus)
		var tailles: Array = []  # après chaque coup qui n'est pas le dernier
		var pire := 0.0
		var avant := 1.0
		var coups := 0
		var attente := 0
		while metier.coupe_en_cours() and tailles.size() < prevus - 1:
			await physics_frame
			var taille: float = metier._montre
			pire = maxf(pire, absf(taille - avant))
			avant = taille
			if metier._coups > coups:  # un coup vient de tomber : la taille d'après se lit un peu plus tard
				coups = metier._coups
				attente = 40
			elif attente > 0:
				attente -= 1
				if attente == 0:
					tailles.append(snappedf(taille, 0.001))
		if tailles.size() < prevus - 1:  # dérangé pendant le travail : un autre
			metier.interrompre()
			continue
		var descend := range(tailles.size()).all(func(i: int) -> bool: return tailles[i] < (1.0 if i == 0 else tailles[i - 1]) - 0.01)
		_verifier(descend, "%s : plus petit à chaque coup %s" % [c.name, tailles])
		_verifier(absf(tailles.back() - reste) < 0.01, "avant le dernier coup, il en reste %.2f" % tailles.back())
		var par_coup := (1.0 - reste) / (prevus - 1)
		_verifier(pire <= PART_MAX_PAR_IMAGE * par_coup, "sans à-coup : %.3f de sa taille au plus d'une image à l'autre, pour %.2f par coup" % [pire, par_coup])
		var au_journal := _lignes.filter(func(ligne: String) -> bool: return ligne.begins_with("[metier] premier coup sur "))
		_verifier(au_journal.size() == 1 and au_journal[0].contains("%d %%" % roundi(reste * 100.0)), "le journal le dit une fois : %s" % [au_journal])
		# Abandonné : il est de nouveau entier.
		metier.interrompre()
		await _images(3)
		_verifier(Arbres.est_debout(c) and Arbres.est_dessine(c), "abandonné avant le dernier coup : il est rendu entier")
		# Repris et mené au bout : il tombe, et donne ce que sa taille promet.
		var sac: Inventaire = root.get_node("Joueur").inventaire
		var possede := sac.compter(metier.ressource)
		var promis: int = metier.buches_de(c)
		if not await _se_placer(c) or not metier.couper(c):
			_verifier(false, "il ne se laisse pas reprendre")
			return
		for i in 900:
			await physics_frame
			if sac.compter(metier.ressource) > possede:
				break
		_verifier(not Arbres.est_debout(c) and sac.compter(metier.ressource) - possede == promis,
			"mené au bout : il cède et donne ses %d %s" % [promis, metier.recolte])
		return
	_verifier(false, "aucun %s ne s'est laissé travailler" % quoi)
