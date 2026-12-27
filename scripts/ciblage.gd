extends Node
## =========================================================================
## ciblage.gd — L'ennemi désigné par un clic droit bref
## =========================================================================
## Nœud "Ciblage" de scenes/player.tscn. Le clic droit lui-même est reconnu par
## dialogue.gd (le même sert à parler aux PNJ et, maintenu, à tourner la
## caméra) : on s'abonne à ses signaux. Un clic à côté d'un ennemi mais tout
## près le prend quand même (ennemi_sous), car les ennemis bougent.
## combat_joueur.gd lit cible_actuelle() au lancer d'une capacité.
##
## La cible est perdue si elle meurt, au clic droit bref dans le vide, avec
## "pause" (Échap) quand aucun panneau n'est ouvert, ou trop loin.
## Réglages : scripts/bdd/data/ciblage.json.

## Une cible vient d'être désignée.
signal cible_changee(ennemi: Node3D)
## Il n'y a plus de cible.
signal cible_perdue

const CHEMIN_REGLAGES := "res://scripts/bdd/data/ciblage.json"
const Cadre := preload("res://scenes/cadre_cible.tscn")
const Explosion := preload("res://scripts/explosion.gd")

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))

var _cible: Node3D
var _cadre: CanvasLayer
var _anneau: MeshInstance3D

@onready var _joueur: Node3D = get_parent()


func _ready() -> void:
	add_to_group("ciblage")
	_cadre = Cadre.instantiate()
	add_child(_cadre)
	_anneau = _creer_anneau()
	add_child(_anneau)
	# Différé : le nœud Dialogue vient après le joueur dans la scène.
	_ecouter_les_clics.call_deferred()


func _ecouter_les_clics() -> void:
	var dialogue := _joueur.get_parent().get_node_or_null("Dialogue")
	if dialogue == null:
		return
	dialogue.personnage_clique.connect(_sur_personnage_clique)
	dialogue.clic_dans_le_vide.connect(_sur_clic_dans_le_vide)


# Un PNJ amical ne devient pas une cible, et n'enlève pas celle qu'on a.
func _sur_personnage_clique(personnage: Node3D) -> void:
	if personnage.is_in_group("ennemis"):
		choisir(personnage)


func _sur_clic_dans_le_vide(point: Vector2) -> void:
	choisir(ennemi_sous(point))


## La cible désignée, vivante, ou null.
func cible_actuelle() -> Node3D:
	if is_instance_valid(_cible) and _cible.est_vivant():
		return _cible
	return null


## Désigne [param ennemi] ; null retire la cible. Sans type : l'ennemi retenu à
## l'appui a pu disparaître avant le relâchement.
func choisir(ennemi) -> void:
	if not is_instance_valid(ennemi) or not ennemi.est_vivant():
		perdre()
		return
	if is_instance_valid(_cible) and ennemi == _cible:
		return
	_cible = ennemi
	_suivre()
	cible_changee.emit(_cible)


func perdre() -> void:
	_cadre.cacher()
	_anneau.visible = false
	if typeof(_cible) == TYPE_NIL:
		return
	_cible = null
	cible_perdue.emit()


func message(texte: String) -> void:
	_cadre.message(texte, reglages["duree_message"])


## L'ennemi vivant sous ce point de l'écran, avec de la marge autour de son
## corps (les ennemis bougent), ou null. Un mur le masque.
func ennemi_sous(point: Vector2) -> Node3D:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var meilleur: Node3D = null
	var ecart_meilleur: float = reglages["rayon_clic_pixels"]
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		var pieds: Vector3 = ennemi.global_position + Vector3(0.0, 0.2, 0.0)
		var hauteur = ennemi.get("hauteur_visee")
		var tete: Vector3 = ennemi.global_position + Vector3(0.0, hauteur if hauteur != null else 1.7, 0.0)
		if not ennemi.est_vivant() or camera.is_position_behind(pieds) \
				or camera.is_position_behind(tete):
			continue
		var proche := Geometry2D.get_closest_point_to_segment(point,
			camera.unproject_position(pieds), camera.unproject_position(tete))
		var ecart := point.distance_to(proche)
		# Un corps long se clique aussi vers la queue ou la tête.
		if ennemi.has_method("axe_visee"):
			var axe: PackedVector3Array = ennemi.axe_visee()
			ecart = minf(ecart, point.distance_to(Geometry2D.get_closest_point_to_segment(point,
				camera.unproject_position(axe[0]), camera.unproject_position(axe[1]))))
		# Un gros corps se clique aussi loin de son axe que sa largeur à l'écran.
		var epaisseur = ennemi.get("rayon_corps")
		if epaisseur != null and epaisseur > 0.0:
			ecart = maxf(ecart - camera.unproject_position(pieds).distance_to(
				camera.unproject_position(pieds + camera.global_basis.x * epaisseur)), 0.0)
		if ecart <= ecart_meilleur and Explosion.voit(_joueur.get_parent(),
				camera.global_position, tete, ennemi):
			meilleur = ennemi
			ecart_meilleur = ecart
	return meilleur


func _process(_delta: float) -> void:
	if typeof(_cible) == TYPE_NIL:
		return
	if cible_actuelle() == null or _joueur.global_position.distance_to(
			_cible.global_position) > reglages["distance_perte"]:
		perdre()
		return
	_suivre()


# _input : avant que les panneaux ne se ferment, pour savoir si l'un d'eux est
# ouvert. L'évènement n'est pas marqué comme traité.
func _input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("pause") and not _panneau_ouvert():
		perdre()


func _panneau_ouvert() -> bool:
	var monde := _joueur.get_parent()
	var hud := monde.get_node_or_null("Hud")
	var dialogue := monde.get_node_or_null("Dialogue")
	var carte := monde.get_node_or_null("Carte")
	return (hud != null and hud.panneau_ouvert != null) \
		or (dialogue != null and dialogue.est_ouvert()) \
		or (carte != null and carte.est_ouverte())


func _suivre() -> void:
	_anneau.visible = true
	var epaisseur = _cible.get("rayon_corps")
	_anneau.scale = Vector3.ONE * maxf((epaisseur if epaisseur != null else 0.0) / 0.6, 1.0)
	_anneau.global_position = _cible.global_position + Vector3(0.0, 0.08, 0.0)
	var modele: Personnage = _cible.personnage
	_cadre.montrer(modele.obtenir_nom(), modele.obtenir_pv(), modele.obtenir_pv_max())


func _creer_anneau() -> MeshInstance3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = Color(0.95, 0.1, 0.1)
	var tore := TorusMesh.new()
	tore.inner_radius = 0.6
	tore.outer_radius = 0.75
	tore.material = matiere
	var anneau := MeshInstance3D.new()
	anneau.mesh = tore
	anneau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	anneau.top_level = true
	anneau.visible = false
	return anneau
