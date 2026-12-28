extends "res://scripts/gestes/deux_dalles.gd"
## =============================================================================
## terrain.gd — Le sol du Néant : deux dalles qui se retournent et qui s'usent
## =============================================================================
## Prend la place du disque de dalle_neant.gd, qui garde le ciel, les éléments posés
## et les chutes. Ce que le rayon efface ne revient jamais : ce nœud vit aussi
## longtemps que le combat, pendant les passages aussi.

## Ce joueur vient de passer sous le sol.
signal tombe(joueur: Node3D)

const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const SAUT_M := 5.0       # au-delà, en une image, c'est qu'on a été posé là
const SOUS_LE_SOL_M := 1.5  # avant que le combat final ne le rattrape
const LOIN_M := 100.0       # au-delà, il est sur une plateforme, pas dans le Néant
const PAS_M := 1.5         # la carte de « place_a_portee »
const PART_SOMBRE := 0.55 # le milieu de la dalle n'est à aucun élément

## Ceux qui se battent, et les éléments posés, donnés par le Sorcier à chaque image.
var joueurs: Array = []
var elements: Array = []

var _neant: Node3D
var _peints := []         # les éléments déjà peints
var _places := {}         # joueur -> où il était à l'image d'avant
var _dessous := {}        # joueur -> vrai tant qu'il est sous le sol


func installer(neant: Node3D) -> void:
	_neant = neant
	if neant is CollisionObject3D:
		neant.collision_layer = 0
	for enfant in neant.get_children():
		if enfant is MeshInstance3D and (enfant.mesh is CylinderMesh or enfant.mesh is TorusMesh):
			enfant.visible = false
	retournees.connect(_repeindre)


func _physics_process(delta: float) -> void:
	super(delta)
	if _peints != elements and not en_retournement:
		_repeindre()
	_decaler_ceux_qu_on_pose()
	_guetter_les_chutes()


func _guetter_les_chutes() -> void:
	for joueur in joueurs:
		if en_retournement or not OutilsJoueur.vivant(joueur):
			continue
		var ici: Vector3 = joueur.global_position - global_position
		var dessous := ici.y < -SOUS_LE_SOL_M and ici.length() < LOIN_M
		if dessous and not _dessous.get(joueur, false):
			tombe.emit(joueur)
		_dessous[joueur] = dessous


# Le combat pose un joueur à un endroit fixe (arrivée, bord) : s'il n'y a plus de sol
# là, il est mis à la place sûre la plus proche.
func _decaler_ceux_qu_on_pose() -> void:
	for joueur in joueurs:
		if not OutilsJoueur.vivant(joueur):
			continue
		var ici: Vector3 = joueur.global_position
		var pose: bool = ici.distance_to(_places.get(joueur, ici)) > SAUT_M \
			and absf(ici.y - global_position.y) < 1.0
		if pose and not entoure(bas, bas.to_local(ici)):
			var place := place_sure(ici)
			if place != Vector3.INF:
				ici = place
				joueur.global_position = ici
				joueur.reset_physics_interpolation()
		_places[joueur] = ici


## La place sûre la plus proche de [param but] où un joueur, en [param depuis], peut
## aller à pied et en sautant (« saut_sur_m » au plus). INF : il n'y en a pas.
func place_a_portee(but: Vector3, depuis: Vector3) -> Vector3:
	var restantes := {}  # les cases sûres où il n'est pas encore allé
	var demi := ceili(float(reglages["rayon_dalle_m"]) / PAS_M)
	for x in range(-demi, demi + 1):
		for z in range(-demi, demi + 1):
			if entoure(bas, bas.to_local(_au_pas(Vector2i(x, z)))):
				restantes[Vector2i(x, z)] = true
	var sauts := []
	var portee := float(reglages["saut_sur_m"]) / PAS_M
	for x in range(-floori(portee), floori(portee) + 1):
		for z in range(-floori(portee), floori(portee) + 1):
			if Vector2(x, z).length() <= portee:
				sauts.append(Vector2i(x, z))
	var suite := restantes.keys()
	suite.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _a_plat(_au_pas(a), depuis) < _a_plat(_au_pas(b), depuis))
	suite.resize(mini(suite.size(), 1))  # il part de la plus proche de lui
	var choisie := Vector3.INF
	while not suite.is_empty():
		var case: Vector2i = suite.pop_back()
		if choisie == Vector3.INF or _a_plat(_au_pas(case), but) < _a_plat(choisie, but):
			choisie = _au_pas(case)
		for saut: Vector2i in sauts:
			if restantes.erase(case + saut):
				suite.append(case + saut)
	return choisie


func _au_pas(case: Vector2i) -> Vector3:
	return global_position + Vector3(case.x, 0.0, case.y) * PAS_M


static func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# Le secteur de chaque élément se peint sur les cases elles-mêmes : une image posée
# par-dessus cacherait les trous. Les secteurs ne tournent pas avec les dalles.
func _repeindre() -> void:
	_peints = elements.duplicate()
	for case: Vector2i in haut.cases():
		haut.peindre(case, haut.teintes[posmod(case.x + case.y, haut.teintes.size())])
	var couleurs: Dictionary = ReglagesBossFinal.lire("ossature")["couleurs"]
	var rayon: float = reglages["rayon_dalle_m"]
	for case: Vector2i in bas.cases():
		var teinte: Color = bas.teintes[posmod(case.x + case.y, bas.teintes.size())]
		var ici: Vector3 = _neant.to_local(bas.to_global(bas.milieu(case)))
		var tour := fposmod(Vector3.BACK.signed_angle_to(ici * Vector3(1, 0, 1), Vector3.UP), TAU) / TAU
		var element: String = ReglagesBossFinal.ELEMENTS[int(tour * ReglagesBossFinal.ELEMENTS.size())]
		if element in elements and Vector2(ici.x, ici.z).length() > rayon * PART_SOMBRE:
			teinte = teinte.lerp(Color(couleurs[element]), 0.45)
		bas.peindre(case, teinte)
	for element in elements:
		var secteur := _neant.get_node_or_null("Secteur_" + element)
		if secteur != null:
			for enfant in secteur.get_children():
				if enfant is MeshInstance3D:
					enfant.visible = false
