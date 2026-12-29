extends SceneTree
## Vérifie roues_et_bielles.gd sur une petite machine faite ici, sans modèle : les roues
## roulent sans glisser, les bielles gardent leur longueur et leurs attaches, dans les deux
## sens et à toute taille. Puis l'ancienne locomotive : ses roues tournent comme avant.
##   godot --headless --path . -s res://scripts/test_roues_et_bielles.gd

const RouesEtBielles := preload("res://scripts/roues_et_bielles.gd")
const ANCIENNE := "res://assets/quaternius/train/locomotive.glb"
const RAYON := 0.5
const MANIVELLE := 0.25
const ESSIEUX := [-1.3, 0.0, 1.3]  # m, le long de la machine
const BRAS := 2.0                  # m, de l'essieu du milieu à la crosse

var _echecs := 0


func _initialize() -> void:
	await process_frame  # avant, rien n'est encore dans l'arbre : pas de place dans le monde
	for avant: float in [1.0, -1.0]:
		for echelle: float in [1.0, 1.3]:
			_tester_une_machine(avant, echelle)
	_tester_ce_qui_manque()
	_tester_l_ancienne()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


# Une machine à trois essieux, l'avant vers le X du modèle ([param avant] : 1 ou -1). À
# gauche le maneton est en haut, à droite il est devant : un quart de tour, comme en vrai.
func _machine(avant: float, echelle: float) -> Node3D:
	var modele := Node3D.new()
	modele.transform.basis = Basis(Vector3.UP, avant * PI / 2.0).scaled(Vector3.ONE * echelle)
	for cote: String in ["G", "D"]:
		# La gauche, en regardant vers l'avant.
		var z := -avant * (0.7 if cote == "G" else -0.7)
		var manivelle := Vector3.UP * MANIVELLE if cote == "G" else Vector3(avant * MANIVELLE, 0.0, 0.0)
		for i in ESSIEUX.size():
			var disque := CylinderMesh.new()
			disque.top_radius = RAYON
			disque.bottom_radius = RAYON
			disque.height = 0.12
			var roue := MeshInstance3D.new()
			roue.name = "Roue_%d_%s" % [i, cote]
			roue.mesh = disque
			roue.rotation.x = PI / 2.0
			roue.position = Vector3(ESSIEUX[i], RAYON, z)
			modele.add_child(roue)
		var maneton := Vector3(0.0, RAYON, z * 1.2) + manivelle
		for piece: Array in [["Bielle_1_", maneton], ["Accouplement_1_", Vector3(0.0, RAYON + 0.1, z * 1.3)],
				["Crosse_1_", Vector3(avant * BRAS, RAYON, z * 1.2)]]:
			var noeud := Node3D.new()
			noeud.name = piece[0] + cote
			noeud.position = piece[1]
			modele.add_child(noeud)
	root.add_child(modele)
	return modele


func _tester_une_machine(avant: float, echelle: float) -> void:
	print("\n-- Avant vers %s, taille %.1f --" % ["+X" if avant > 0.0 else "-X", echelle])
	var modele := _machine(avant, echelle)
	var pieces := RouesEtBielles.new(modele)
	var repos := {}
	for noeud: Node3D in modele.get_children():
		repos[noeud] = noeud.transform
	_verifier(pieces.resume() == "6 roues, 2 bielles", "le journal dira : %s" % pieces.resume())
	pieces.placer(0.0)
	_verifier(_au_repos(repos), "à l'arrêt, rien ne bouge")

	var roue: Node3D = modele.get_node("Roue_1_G")
	var haut: Vector3 = roue.global_transform.affine_inverse() * (roue.global_position + Vector3.UP * RAYON * echelle)
	pieces.placer(0.05)
	var pas: Vector3 = roue.global_transform * haut - (roue.global_position + Vector3.UP * RAYON * echelle)
	_verifier(pas.z < 0.0 and absf(pas.length() - 0.05 * echelle) < 0.002, "le haut de la roue va vers l'avant, sans glisser")

	var faux := {}
	var crosses := {"G": [], "D": []}
	for k in 72:
		pieces.placer(k * TAU * RAYON / 36.0)  # deux tours, de 10 en 10 degrés
		for cote: String in ["G", "D"]:
			var bielle: Node3D = modele.get_node("Bielle_1_" + cote)
			var crosse: Node3D = modele.get_node("Crosse_1_" + cote)
			var accouplement: Node3D = modele.get_node("Accouplement_1_" + cote)
			var maneton: Vector3 = repos[bielle].origin
			for i in ESSIEUX.size():
				var essieu: Node3D = modele.get_node("Roue_%d_%s" % [i, cote])
				# Le trou du maneton, percé dans chaque roue au même endroit.
				var trou: Vector3 = maneton + Vector3(ESSIEUX[i], 0.0, 0.0)
				var ici: Vector3 = essieu.transform * (repos[essieu].affine_inverse() * trou)
				if i == 1 and ici.distance_to(bielle.position) > 0.001:
					faux["la bielle quitte le maneton"] = true
				var barre: Vector3 = accouplement.transform * (repos[accouplement].affine_inverse() * trou)
				if ici.distance_to(barre) > 0.001:
					faux["l'accouplement quitte une roue"] = true
			var bout: Vector3 = bielle.transform * (repos[bielle].affine_inverse() * repos[crosse].origin)
			if bout.distance_to(crosse.position) > 0.001:
				faux["la bielle quitte la crosse"] = true
			var glisse: Vector3 = crosse.position - repos[crosse].origin
			if absf(glisse.y) + absf(glisse.z) > 0.001 or not crosse.basis.is_equal_approx(repos[crosse].basis):
				faux["la crosse sort de sa glissière"] = true
			crosses[cote].append(crosse.position.x)
	_verifier(faux.is_empty(), "pendant deux tours, tout reste attaché %s" % [faux.keys()])
	for cote: String in crosses:
		var course: float = crosses[cote].max() - crosses[cote].min()
		_verifier(absf(course - 2.0 * MANIVELLE) < 0.01, "côté %s : la crosse va et vient de %.2f m" % [cote, course])
	pieces.placer(TAU * RAYON * 1000.0)
	_verifier(_au_repos(repos, 0.01), "après mille tours, rien ne s'est décalé")
	modele.free()


func _au_repos(repos: Dictionary, marge := 0.0001) -> bool:
	for noeud: Node3D in repos:
		var avant: Transform3D = repos[noeud]
		var tourne := (noeud.basis.x - avant.basis.x).length() + (noeud.basis.y - avant.basis.y).length()
		if noeud.position.distance_to(avant.origin) > marge or tourne > marge:
			return false
	return true


func _tester_ce_qui_manque() -> void:
	print("\n-- Ce qui manque --")
	var wagon := _machine(1.0, 1.0)
	for cote: String in ["G", "D"]:
		for nom: String in ["Bielle_1_", "Crosse_1_", "Accouplement_1_"]:
			wagon.get_node(nom + cote).free()
	var pieces := RouesEtBielles.new(wagon)
	var avant: Basis = wagon.get_node("Roue_0_G").basis
	pieces.placer(0.3)
	_verifier(not pieces.est_vide() and not wagon.get_node("Roue_0_G").basis.is_equal_approx(avant), "sans bielles, les roues tournent")
	wagon.free()

	var sans_crosse := _machine(1.0, 1.0)
	sans_crosse.get_node("Crosse_1_G").free()
	var bielle: Node3D = sans_crosse.get_node("Bielle_1_G")
	var ici := bielle.transform
	RouesEtBielles.new(sans_crosse).placer(0.3)
	_verifier(bielle.transform == ici, "une bielle sans crosse reste en place, sans erreur")
	sans_crosse.free()

	var vide := Node3D.new()
	_verifier(RouesEtBielles.new(vide).est_vide(), "un modèle d'un seul morceau : rien à tourner")
	vide.free()


# Celle de la carte de jeu : le calcul d'avant, recopié ici.
func _tester_l_ancienne() -> void:
	print("\n-- L'ancienne locomotive --")
	var modele: Node3D = load(ANCIENNE).instantiate()
	modele.transform.basis = Basis(Vector3.UP, -PI / 2.0).scaled(Vector3.ONE * 1.6)
	root.add_child(modele)
	var roues := modele.find_children("*Wheel*", "MeshInstance3D", true, false)
	var attendu := {}
	for roue: MeshInstance3D in roues:
		var ici := roue.transform * roue.get_aabb()
		var tour := Basis(Vector3.BACK, 7.3 / (ici.size.y / 2.0 * 1.6))
		var centre := ici.get_center()
		attendu[roue] = Transform3D(tour, centre - tour * centre) * roue.transform
	RouesEtBielles.new(modele, "*Wheel*").placer(7.3 / 1.6)
	_verifier(roues.size() > 0 and roues.all(func(r: Node3D) -> bool: return r.transform.is_equal_approx(attendu[r])),
		"ses %d roues tournent exactement comme avant" % roues.size())
	modele.free()
