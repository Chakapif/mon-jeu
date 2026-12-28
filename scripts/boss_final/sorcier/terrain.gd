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
